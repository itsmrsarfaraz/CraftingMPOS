import 'dart:math';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../inventory/services/stock_transaction_helper.dart';
import '../models/checkout_models.dart';

class CheckoutService {
  CheckoutService(this._database)
    : _stockHelper = StockTransactionHelper(_database);

  final AppDatabase _database;
  final StockTransactionHelper _stockHelper;

  static const int _maxSqliteInteger = 0x7FFFFFFFFFFFFFFF;
  static final BigInt _maxBigInt = BigInt.from(_maxSqliteInteger);

  static final Random _random = Random.secure();

  /// Completes a sale atomically.
  ///
  /// If any validation, payment, stock, or database operation fails,
  /// the entire transaction is rolled back.
  Future<CheckoutResult> checkout(CheckoutRequest request) {
    return _database.transaction(() async {
      return _performCheckout(request);
    });
  }

  Future<CheckoutResult> _performCheckout(CheckoutRequest request) async {
    _validateRequest(request);

    final now = DateTime.now();

    // Validate active branch and cashier.
    await _stockHelper.requireActiveBranch(
      businessId: request.businessId,
      branchId: request.branchId,
    );

    await _stockHelper.validateActiveUser(
      businessId: request.businessId,
      userId: request.cashierUserId,
    );

    // Every cashier must have an explicit branch assignment.
    final assignment =
        await (_database.select(_database.userBranches)..where(
              (table) =>
                  table.userId.equals(request.cashierUserId) &
                  table.branchId.equals(request.branchId),
            ))
            .getSingleOrNull();

    if (assignment == null) {
      throw StateError('Cashier is not assigned to the selected branch.');
    }

    // A variant must appear only once in the checkout request.
    final variantIds = request.lines.map((line) => line.variantId).toSet();

    if (variantIds.length != request.lines.length) {
      throw ArgumentError(
        'A product variant cannot appear more than once in a checkout.',
      );
    }

    final preparedLines = <_PreparedLine>[];

    var subtotal = BigInt.zero;

    // Load authoritative product and variant information.
    for (final line in request.lines) {
      final variant = await _stockHelper.requireActiveVariant(
        businessId: request.businessId,
        variantId: line.variantId,
      );

      final product =
          await (_database.select(_database.products)..where(
                (table) =>
                    table.id.equals(variant.productId) &
                    table.businessId.equals(request.businessId),
              ))
              .getSingleOrNull();

      if (product == null || !product.isActive) {
        throw StateError('Product is unavailable.');
      }

      final gross = _calculateLineGross(
        quantityMilliunits: line.quantityMilliunits,
        unitPricePaisa: variant.sellingPrice,
      );

      final lineDiscount = BigInt.from(line.discountPaisa);

      if (lineDiscount > gross) {
        throw ArgumentError(
          'Line discount cannot exceed the line gross amount.',
        );
      }

      final lineTotal = gross - lineDiscount;

      subtotal += lineTotal;

      _ensureSqliteRange(subtotal, 'Subtotal');

      preparedLines.add(
        _PreparedLine(
          request: line,
          product: product,
          variant: variant,
          lineTotalPaisa: lineTotal.toInt(),
        ),
      );
    }

    final saleDiscount = BigInt.from(request.discountPaisa);
    final tax = BigInt.from(request.taxPaisa);

    if (saleDiscount > subtotal) {
      throw ArgumentError('Sale discount cannot exceed the subtotal.');
    }

    final grandTotal = subtotal - saleDiscount + tax;

    _ensureSqliteRange(grandTotal, 'Grand total');

    // Calculate and validate payment tenders.
    var amountPaid = BigInt.zero;
    var cashTender = BigInt.zero;

    for (final payment in request.payments) {
      final amount = BigInt.from(payment.amountPaisa);

      amountPaid += amount;

      if (payment.method == CheckoutPaymentMethod.cash) {
        cashTender += amount;
      }
    }

    _ensureSqliteRange(amountPaid, 'Amount paid');

    if (amountPaid < grandTotal) {
      throw StateError(
        'Insufficient payment. Required: ${grandTotal.toInt()} paisa.',
      );
    }

    final change = amountPaid - grandTotal;

    if (change > cashTender) {
      throw StateError('Change due cannot exceed the cash tender received.');
    }

    _ensureSqliteRange(change, 'Change');

    final saleId = StockTransactionHelper.newId('sale');
    final receiptNumber = _generateReceiptNumber();

    final subtotalPaisa = subtotal.toInt();
    final discountPaisa = saleDiscount.toInt();
    final taxPaisa = tax.toInt();
    final grandTotalPaisa = grandTotal.toInt();
    final amountPaidPaisa = amountPaid.toInt();
    final changePaisa = change.toInt();

    // Insert sale header.
    await _database
        .into(_database.sales)
        .insert(
          SalesCompanion.insert(
            id: saleId,
            businessId: request.businessId,
            branchId: request.branchId,
            cashierUserId: request.cashierUserId,
            receiptNumber: receiptNumber,
            subtotalPaisa: subtotalPaisa,
            discountPaisa: Value(discountPaisa),
            taxPaisa: Value(taxPaisa),
            grandTotalPaisa: grandTotalPaisa,
            amountPaidPaisa: amountPaidPaisa,
            changePaisa: Value(changePaisa),
            createdAt: now,
            updatedAt: now,
          ),
        );

    // Insert immutable sale-item snapshots.
    for (final prepared in preparedLines) {
      await _database
          .into(_database.saleItems)
          .insert(
            SaleItemsCompanion.insert(
              id: StockTransactionHelper.newId('saleitem'),
              businessId: request.businessId,
              saleId: saleId,
              productId: prepared.product.id,
              variantId: prepared.variant.id,
              productName: prepared.product.name,
              variantName: prepared.variant.name,
              sku: Value(prepared.variant.sku),
              unit: prepared.variant.unit,
              quantityMilliunits: prepared.request.quantityMilliunits,
              unitPricePaisa: prepared.variant.sellingPrice,
              discountPaisa: Value(prepared.request.discountPaisa),
              lineTotalPaisa: prepared.lineTotalPaisa,
            ),
          );
    }

    // Insert individual payment records.
    for (final payment in request.payments) {
      await _database
          .into(_database.salePayments)
          .insert(
            SalePaymentsCompanion.insert(
              id: StockTransactionHelper.newId('payment'),
              businessId: request.businessId,
              saleId: saleId,
              paymentMethod: Value(payment.method.databaseValue),
              amountPaisa: payment.amountPaisa,
              referenceNumber: Value(payment.referenceNumber),
              createdAt: now,
            ),
          );
    }

    // Deduct tracked inventory and record sale movements.
    for (final prepared in preparedLines) {
      if (!prepared.variant.trackStock) {
        continue;
      }

      final quantity = prepared.request.quantityMilliunits;

      await _stockHelper.applyStockDelta(
        businessId: request.businessId,
        branchId: request.branchId,
        variantId: prepared.variant.id,
        delta: -quantity,
      );

      await _stockHelper.insertMovement(
        businessId: request.businessId,
        branchId: request.branchId,
        variantId: prepared.variant.id,
        movementType: 'sale',
        quantityDeltaMilliunits: -quantity,
        unitCostPaisa: prepared.variant.costPrice,
        referenceType: 'sale',
        referenceId: saleId,
        createdByUserId: request.cashierUserId,
        createdAt: now,
      );
    }

    return CheckoutResult(
      saleId: saleId,
      receiptNumber: receiptNumber,
      subtotalPaisa: subtotalPaisa,
      discountPaisa: discountPaisa,
      taxPaisa: taxPaisa,
      grandTotalPaisa: grandTotalPaisa,
      amountPaidPaisa: amountPaidPaisa,
      changePaisa: changePaisa,
      itemCount: preparedLines.length,
    );
  }

  void _validateRequest(CheckoutRequest request) {
    if (request.businessId.trim().isEmpty ||
        request.branchId.trim().isEmpty ||
        request.cashierUserId.trim().isEmpty) {
      throw ArgumentError('Business, branch, and cashier are required.');
    }

    if (request.lines.isEmpty) {
      throw ArgumentError('Checkout must contain at least one item.');
    }

    if (request.discountPaisa < 0 || request.taxPaisa < 0) {
      throw ArgumentError('Discount and tax cannot be negative.');
    }

    for (final line in request.lines) {
      if (line.variantId.trim().isEmpty) {
        throw ArgumentError('Variant ID is required.');
      }

      if (line.quantityMilliunits <= 0 ||
          line.quantityMilliunits > _maxSqliteInteger) {
        throw ArgumentError('Invalid checkout quantity.');
      }

      if (line.discountPaisa < 0) {
        throw ArgumentError('Line discount cannot be negative.');
      }
    }

    for (final payment in request.payments) {
      if (payment.amountPaisa <= 0 || payment.amountPaisa > _maxSqliteInteger) {
        throw ArgumentError('Payment amount must be positive.');
      }

      if (payment.referenceNumber != null &&
          payment.referenceNumber!.length > 100) {
        throw ArgumentError('Payment reference is too long.');
      }
    }
  }

  /// Calculates quantity × unit price and rounds half-up to paisa.
  ///
  /// Quantity is in milliunits and unit price is in paisa.
  BigInt _calculateLineGross({
    required int quantityMilliunits,
    required int unitPricePaisa,
  }) {
    if (unitPricePaisa < 0 || unitPricePaisa > _maxSqliteInteger) {
      throw StateError('Stored selling price is invalid.');
    }

    final numerator =
        BigInt.from(quantityMilliunits) * BigInt.from(unitPricePaisa);

    final rounded = (numerator + BigInt.from(500)) ~/ BigInt.from(1000);

    _ensureSqliteRange(rounded, 'Line gross');

    return rounded;
  }

  void _ensureSqliteRange(BigInt value, String field) {
    if (value < BigInt.zero || value > _maxBigInt) {
      throw StateError('$field exceeds the supported database range.');
    }
  }

  String _generateReceiptNumber() {
    final timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    final randomSuffix = List<int>.generate(
      4,
      (_) => _random.nextInt(256),
    ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

    return 'RCP-$timestamp-$randomSuffix';
  }
}

class _PreparedLine {
  const _PreparedLine({
    required this.request,
    required this.product,
    required this.variant,
    required this.lineTotalPaisa,
  });

  final CheckoutLineRequest request;
  final Product product;
  final ProductVariant variant;
  final int lineTotalPaisa;
}
