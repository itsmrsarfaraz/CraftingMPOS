import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';

import 'package:crafting_mpos/core/database/app_database.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  final now = DateTime.utc(2026, 12, 17);

  Future<void> createBusinessFixture({
    String businessId = 'business-001',
    String userId = 'user-001',
    String branchId = 'branch-001',
  }) async {
    await database.createBusinessSettings(
      BusinessSettingsCompanion.insert(
        id: businessId,
        businessName: 'Test Business $businessId',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await database.createUser(
      UsersCompanion.insert(
        id: userId,
        businessId: businessId,
        username: 'cashier-$userId',
        displayName: 'Test Cashier',
        passwordHash: 'test-password-hash',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await database.createBranch(
      BranchesCompanion.insert(
        id: branchId,
        businessId: businessId,
        name: 'Main Branch',
        code: 'MAIN-$branchId',
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  SalesCompanion sale({
    String id = 'sale-001',
    String businessId = 'business-001',
    String branchId = 'branch-001',
    String cashierUserId = 'user-001',
    String receiptNumber = 'RCP-001',
    String status = 'completed',
    int subtotalPaisa = 15000,
    int discountPaisa = 0,
    int taxPaisa = 0,
    int grandTotalPaisa = 15000,
    int amountPaidPaisa = 15000,
    int changePaisa = 0,
  }) {
    return SalesCompanion.insert(
      id: id,
      businessId: businessId,
      branchId: branchId,
      cashierUserId: cashierUserId,
      receiptNumber: receiptNumber,
      status: Value(status),
      subtotalPaisa: subtotalPaisa,
      discountPaisa: Value(discountPaisa),
      taxPaisa: Value(taxPaisa),
      grandTotalPaisa: grandTotalPaisa,
      amountPaidPaisa: amountPaidPaisa,
      changePaisa: Value(changePaisa),
      createdAt: now,
      updatedAt: now,
    );
  }

  SaleItemsCompanion item({
    String id = 'item-001',
    String businessId = 'business-001',
    String saleId = 'sale-001',
    String productId = 'product-001',
    String variantId = 'variant-001',
    String productName = 'Test Product',
    String variantName = 'Default',
    String? sku,
    String unit = 'piece',
    int quantityMilliunits = 1000,
    int unitPricePaisa = 15000,
    int discountPaisa = 0,
    int lineTotalPaisa = 15000,
  }) {
    return SaleItemsCompanion.insert(
      id: id,
      businessId: businessId,
      saleId: saleId,
      productId: productId,
      variantId: variantId,
      productName: productName,
      variantName: variantName,
      sku: Value(sku),
      unit: unit,
      quantityMilliunits: quantityMilliunits,
      unitPricePaisa: unitPricePaisa,
      discountPaisa: Value(discountPaisa),
      lineTotalPaisa: lineTotalPaisa,
    );
  }

  SalePaymentsCompanion payment({
    String id = 'payment-001',
    String businessId = 'business-001',
    String saleId = 'sale-001',
    String paymentMethod = 'cash',
    int amountPaisa = 15000,
    String? referenceNumber,
  }) {
    return SalePaymentsCompanion.insert(
      id: id,
      businessId: businessId,
      saleId: saleId,
      paymentMethod: Value(paymentMethod),
      amountPaisa: amountPaisa,
      referenceNumber: Value(referenceNumber),
      createdAt: now,
    );
  }

  Future<void> insertSale(SalesCompanion companion) async {
    await database.into(database.sales).insert(companion);
  }

  Future<void> insertItem(SaleItemsCompanion companion) async {
    await database.into(database.saleItems).insert(companion);
  }

  Future<void> insertPayment(SalePaymentsCompanion companion) async {
    await database.into(database.salePayments).insert(companion);
  }

  group('Sales Database Tables', () {
    setUp(() async {
      await createBusinessFixture();
    });

    test('A sale can be saved and retrieved', () async {
      await insertSale(sale());

      final result = await database.select(database.sales).getSingle();

      expect(result.id, 'sale-001');
      expect(result.businessId, 'business-001');
      expect(result.receiptNumber, 'RCP-001');
      expect(result.status, 'completed');
      expect(result.grandTotalPaisa, 15000);
    });

    test('A sale item can be saved without an SKU', () async {
      await insertSale(sale());
      await insertItem(item(sku: null));

      final result = await database.select(database.saleItems).getSingle();

      expect(result.sku, isNull);
      expect(result.productName, 'Test Product');
      expect(result.variantName, 'Default');
      expect(result.quantityMilliunits, 1000);
      expect(result.unitPricePaisa, 15000);
    });

    test('A sale payment can be saved', () async {
      await insertSale(sale());
      await insertPayment(payment());

      final result = await database.select(database.salePayments).getSingle();

      expect(result.paymentMethod, 'cash');
      expect(result.amountPaisa, 15000);
      expect(result.referenceNumber, isNull);
    });

    test('A sale can have multiple payment records', () async {
      await insertSale(sale(amountPaidPaisa: 15000));

      await insertPayment(payment(id: 'payment-001', amountPaisa: 5000));

      await insertPayment(
        payment(
          id: 'payment-002',
          paymentMethod: 'card',
          amountPaisa: 10000,
          referenceNumber: 'CARD-REF-001',
        ),
      );

      final payments = await database.select(database.salePayments).get();

      expect(payments, hasLength(2));
      expect(
        payments.fold<int>(0, (total, entry) => total + entry.amountPaisa),
        15000,
      );
    });

    test(
      'Duplicate receipt numbers are rejected within one business',
      () async {
        await insertSale(sale());

        await expectLater(
          insertSale(sale(id: 'sale-002', receiptNumber: 'RCP-001')),
          throwsA(isA<Exception>()),
        );
      },
    );

    test(
      'The same receipt number is allowed in different businesses',
      () async {
        await createBusinessFixture(
          businessId: 'business-002',
          userId: 'user-002',
          branchId: 'branch-002',
        );

        await insertSale(sale());

        await insertSale(
          sale(
            id: 'sale-002',
            businessId: 'business-002',
            branchId: 'branch-002',
            cashierUserId: 'user-002',
            receiptNumber: 'RCP-001',
          ),
        );

        final sales = await database.select(database.sales).get();

        expect(sales, hasLength(2));
      },
    );

    test('A sale cannot reference another business branch', () async {
      await createBusinessFixture(
        businessId: 'business-002',
        userId: 'user-002',
        branchId: 'branch-002',
      );

      await expectLater(
        insertSale(sale(branchId: 'branch-002')),
        throwsA(isA<Exception>()),
      );
    });

    test('A sale item cannot reference another business sale', () async {
      await createBusinessFixture(
        businessId: 'business-002',
        userId: 'user-002',
        branchId: 'branch-002',
      );

      await insertSale(sale());

      await expectLater(
        insertItem(item(businessId: 'business-002')),
        throwsA(isA<Exception>()),
      );
    });

    test('A payment cannot reference another business sale', () async {
      await createBusinessFixture(
        businessId: 'business-002',
        userId: 'user-002',
        branchId: 'branch-002',
      );

      await insertSale(sale());

      await expectLater(
        insertPayment(payment(businessId: 'business-002')),
        throwsA(isA<Exception>()),
      );
    });

    test(
      'Sale items preserve historical product snapshots without catalog FKs',
      () async {
        await insertSale(sale());

        await insertItem(
          item(
            productId: 'deleted-product-123',
            variantId: 'deleted-variant-123',
            productName: 'Historical Product Name',
            variantName: 'Historical Variant',
            sku: 'OLD-SKU-001',
          ),
        );

        final result = await database.select(database.saleItems).getSingle();

        expect(result.productId, 'deleted-product-123');
        expect(result.variantId, 'deleted-variant-123');
        expect(result.productName, 'Historical Product Name');
        expect(result.variantName, 'Historical Variant');
        expect(result.sku, 'OLD-SKU-001');
      },
    );

    test('Negative sale subtotal is rejected', () async {
      await expectLater(
        insertSale(
          sale(subtotalPaisa: -1, grandTotalPaisa: -1, amountPaidPaisa: -1),
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('Discount greater than subtotal is rejected', () async {
      await expectLater(
        insertSale(
          sale(
            subtotalPaisa: 10000,
            discountPaisa: 11000,
            grandTotalPaisa: 0,
            amountPaidPaisa: 0,
          ),
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('Incorrect grand total is rejected', () async {
      await expectLater(
        insertSale(
          sale(
            subtotalPaisa: 15000,
            grandTotalPaisa: 14000,
            amountPaidPaisa: 14000,
          ),
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('Payment amount below grand total is rejected', () async {
      await expectLater(
        insertSale(sale(grandTotalPaisa: 15000, amountPaidPaisa: 14000)),
        throwsA(isA<Exception>()),
      );
    });

    test('Incorrect change amount is rejected', () async {
      await expectLater(
        insertSale(
          sale(
            grandTotalPaisa: 15000,
            amountPaidPaisa: 20000,
            changePaisa: 1000,
          ),
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('Unsupported sale status is rejected', () async {
      await expectLater(
        insertSale(sale(status: 'pending')),
        throwsA(isA<Exception>()),
      );
    });

    test('A sale item with zero quantity is rejected', () async {
      await insertSale(sale());

      await expectLater(
        insertItem(item(quantityMilliunits: 0)),
        throwsA(isA<Exception>()),
      );
    });

    test('A sale item with negative price is rejected', () async {
      await insertSale(sale());

      await expectLater(
        insertItem(item(unitPricePaisa: -1, lineTotalPaisa: 0)),
        throwsA(isA<Exception>()),
      );
    });

    test('A sale item with negative discount is rejected', () async {
      await insertSale(sale());

      await expectLater(
        insertItem(item(discountPaisa: -1)),
        throwsA(isA<Exception>()),
      );
    });

    test('A payment with zero amount is rejected', () async {
      await insertSale(sale());

      await expectLater(
        insertPayment(payment(amountPaisa: 0)),
        throwsA(isA<Exception>()),
      );
    });

    test('An unsupported payment method is rejected', () async {
      await insertSale(sale());

      await expectLater(
        insertPayment(payment(paymentMethod: 'crypto')),
        throwsA(isA<Exception>()),
      );
    });
  });
}
