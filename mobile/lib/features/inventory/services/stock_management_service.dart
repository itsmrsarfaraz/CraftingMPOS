import '../../../core/database/app_database.dart';
import '../models/stock_movement_type.dart';
import 'stock_transaction_helper.dart';

class StockManagementService {
  StockManagementService(this._database)
    : _stockHelper = StockTransactionHelper(_database);

  final AppDatabase _database;
  final StockTransactionHelper _stockHelper;

  Future<void> recordMovement({
    required String businessId,
    required String branchId,
    required String variantId,
    required StockMovementType type,
    required int quantityMilliunits,
    int? unitCostPaisa,
    String? referenceType,
    String? referenceId,
    String? note,
    String? createdByUserId,
  }) async {
    if (quantityMilliunits <= 0) {
      throw ArgumentError.value(
        quantityMilliunits,
        'quantityMilliunits',
        'Quantity must be greater than zero.',
      );
    }

    if (type.isTransfer) {
      throw ArgumentError('Use transferStock() for branch transfers.');
    }

    if (unitCostPaisa != null && unitCostPaisa < 0) {
      throw ArgumentError.value(
        unitCostPaisa,
        'unitCostPaisa',
        'Unit cost cannot be negative.',
      );
    }

    await _database.transaction(() async {
      await _stockHelper.requireActiveBranch(
        businessId: businessId,
        branchId: branchId,
      );

      final variant = await _stockHelper.requireActiveVariant(
        businessId: businessId,
        variantId: variantId,
      );

      if (createdByUserId != null) {
        await _stockHelper.validateActiveUser(
          businessId: businessId,
          userId: createdByUserId,
        );
      }

      if (!variant.trackStock) {
        return;
      }

      final delta = type.increasesStock
          ? quantityMilliunits
          : -quantityMilliunits;

      await _stockHelper.applyStockDelta(
        businessId: businessId,
        branchId: branchId,
        variantId: variant.id,
        delta: delta,
      );

      await _stockHelper.insertMovement(
        businessId: businessId,
        branchId: branchId,
        variantId: variantId,
        movementType: type.databaseValue,
        quantityDeltaMilliunits: delta,
        unitCostPaisa: unitCostPaisa,
        referenceType: referenceType,
        referenceId: referenceId,
        note: note,
        createdByUserId: createdByUserId,
      );
    });
  }

  Future<void> transferStock({
    required String businessId,
    required String sourceBranchId,
    required String destinationBranchId,
    required String variantId,
    required int quantityMilliunits,
    String? note,
    String? createdByUserId,
  }) async {
    if (quantityMilliunits <= 0) {
      throw ArgumentError.value(
        quantityMilliunits,
        'quantityMilliunits',
        'Transfer quantity must be greater than zero.',
      );
    }

    if (sourceBranchId == destinationBranchId) {
      throw ArgumentError('Source and destination branches must be different.');
    }

    await _database.transaction(() async {
      await _stockHelper.requireActiveBranch(
        businessId: businessId,
        branchId: sourceBranchId,
      );

      await _stockHelper.requireActiveBranch(
        businessId: businessId,
        branchId: destinationBranchId,
      );

      final variant = await _stockHelper.requireActiveVariant(
        businessId: businessId,
        variantId: variantId,
      );

      if (createdByUserId != null) {
        await _stockHelper.validateActiveUser(
          businessId: businessId,
          userId: createdByUserId,
        );
      }

      if (!variant.trackStock) {
        return;
      }

      final transferGroupId = StockTransactionHelper.newId('transfer');
      final now = DateTime.now();

      await _stockHelper.applyStockDelta(
        businessId: businessId,
        branchId: sourceBranchId,
        variantId: variantId,
        delta: -quantityMilliunits,
      );

      await _stockHelper.applyStockDelta(
        businessId: businessId,
        branchId: destinationBranchId,
        variantId: variantId,
        delta: quantityMilliunits,
      );

      await _stockHelper.insertMovement(
        businessId: businessId,
        branchId: sourceBranchId,
        variantId: variantId,
        movementType: StockMovementType.transferOut.databaseValue,
        quantityDeltaMilliunits: -quantityMilliunits,
        transferGroupId: transferGroupId,
        note: note,
        createdByUserId: createdByUserId,
        createdAt: now,
      );

      await _stockHelper.insertMovement(
        businessId: businessId,
        branchId: destinationBranchId,
        variantId: variantId,
        movementType: StockMovementType.transferIn.databaseValue,
        quantityDeltaMilliunits: quantityMilliunits,
        transferGroupId: transferGroupId,
        note: note,
        createdByUserId: createdByUserId,
        createdAt: now,
      );
    });
  }
}
