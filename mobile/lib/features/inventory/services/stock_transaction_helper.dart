import 'dart:math';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';

/// Shared stock operations for callers that already own a database
/// transaction.
///
/// IMPORTANT: Every public operation in this class must be called from
/// inside the caller's database transaction.
class StockTransactionHelper {
  StockTransactionHelper(this._database);

  final AppDatabase _database;

  static final Random _random = Random.secure();

  static const int _maxSqliteInteger = 0x7FFFFFFFFFFFFFFF;
  static const int _minSqliteInteger = -0x8000000000000000;

  static String newId(String prefix) {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    final value = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();

    return '$prefix-$value';
  }

  Future<Branche> requireActiveBranch({
    required String businessId,
    required String branchId,
  }) async {
    final branch =
        await (_database.select(_database.branches)..where(
              (table) =>
                  table.id.equals(branchId) &
                  table.businessId.equals(businessId),
            ))
            .getSingleOrNull();

    if (branch == null || !branch.isActive) {
      throw StateError(
        'Branch does not exist, is inactive, or belongs to another business.',
      );
    }

    return branch;
  }

  Future<ProductVariant> requireActiveVariant({
    required String businessId,
    required String variantId,
  }) async {
    final variant =
        await (_database.select(_database.productVariants)..where(
              (table) =>
                  table.id.equals(variantId) &
                  table.businessId.equals(businessId),
            ))
            .getSingleOrNull();

    if (variant == null || !variant.isActive) {
      throw StateError(
        'Product variant does not exist, is inactive, or belongs to another business.',
      );
    }

    final product =
        await (_database.select(_database.products)..where(
              (table) =>
                  table.id.equals(variant.productId) &
                  table.businessId.equals(businessId),
            ))
            .getSingleOrNull();

    if (product == null || !product.isActive) {
      throw StateError(
        'Parent product does not exist, is inactive, or belongs to another business.',
      );
    }

    return variant;
  }

  Future<void> validateActiveUser({
    required String businessId,
    required String userId,
  }) async {
    final user =
        await (_database.select(_database.users)..where(
              (table) =>
                  table.id.equals(userId) & table.businessId.equals(businessId),
            ))
            .getSingleOrNull();

    if (user == null || !user.isActive) {
      throw StateError(
        'User does not exist, is inactive, or belongs to another business.',
      );
    }
  }

  Future<int> getAvailableStock({
    required String businessId,
    required String branchId,
    required String variantId,
  }) async {
    final stock =
        await (_database.select(_database.branchStocks)..where(
              (table) =>
                  table.businessId.equals(businessId) &
                  table.branchId.equals(branchId) &
                  table.variantId.equals(variantId),
            ))
            .getSingleOrNull();

    return stock?.quantityMilliunits ?? 0;
  }

  Future<void> applyStockDelta({
    required String businessId,
    required String branchId,
    required String variantId,
    required int delta,
  }) async {
    if (delta == 0 || delta == _minSqliteInteger) {
      throw ArgumentError.value(
        delta,
        'delta',
        'Stock change must be non-zero and within the supported integer range.',
      );
    }

    if (delta > _maxSqliteInteger || delta < _minSqliteInteger) {
      throw ArgumentError.value(
        delta,
        'delta',
        'Stock change exceeds the supported integer range.',
      );
    }

    final existingStock =
        await (_database.select(_database.branchStocks)..where(
              (table) =>
                  table.businessId.equals(businessId) &
                  table.branchId.equals(branchId) &
                  table.variantId.equals(variantId),
            ))
            .getSingleOrNull();

    final currentQuantity = existingStock?.quantityMilliunits ?? 0;

    if (currentQuantity < 0) {
      throw StateError('Stored stock quantity is invalid.');
    }

    if (delta > 0 && currentQuantity > _maxSqliteInteger - delta) {
      throw StateError('Stock quantity exceeds the supported integer range.');
    }

    if (delta < 0 && currentQuantity < -delta) {
      throw StateError(
        'Insufficient stock. Available: $currentQuantity, requested: ${-delta}.',
      );
    }

    final newQuantity = currentQuantity + delta;
    final now = DateTime.now();

    if (existingStock == null) {
      await _database
          .into(_database.branchStocks)
          .insert(
            BranchStocksCompanion.insert(
              id: newId('stock'),
              businessId: businessId,
              branchId: branchId,
              variantId: variantId,
              quantityMilliunits: Value(newQuantity),
              updatedAt: now,
            ),
          );
    } else {
      await (_database.update(
        _database.branchStocks,
      )..where((table) => table.id.equals(existingStock.id))).write(
        BranchStocksCompanion(
          quantityMilliunits: Value(newQuantity),
          updatedAt: Value(now),
        ),
      );
    }
  }

  Future<void> insertMovement({
    required String businessId,
    required String branchId,
    required String variantId,
    required String movementType,
    required int quantityDeltaMilliunits,
    int? unitCostPaisa,
    String? referenceType,
    String? referenceId,
    String? transferGroupId,
    String? note,
    String? createdByUserId,
    DateTime? createdAt,
  }) async {
    await _database
        .into(_database.stockMovements)
        .insert(
          StockMovementsCompanion.insert(
            id: newId('movement'),
            businessId: businessId,
            branchId: branchId,
            variantId: variantId,
            movementType: movementType,
            quantityDeltaMilliunits: quantityDeltaMilliunits,
            unitCostPaisa: Value(unitCostPaisa),
            referenceType: Value(referenceType),
            referenceId: Value(referenceId),
            transferGroupId: Value(transferGroupId),
            note: Value(note),
            createdByUserId: Value(createdByUserId),
            createdAt: createdAt ?? DateTime.now(),
          ),
        );
  }
}
