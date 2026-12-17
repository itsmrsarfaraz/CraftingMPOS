import 'dart:math';

import 'package:drift/drift.dart';

import 'package:crafting_mpos/core/database/app_database.dart';

class ProductCodeService {
  ProductCodeService(this._database);

  final AppDatabase _database;

  static final Random _random = Random.secure();

  static String _newId(String prefix) {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));

    final value = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();

    return '$prefix-$value';
  }

  static String _normalizeCodeType(String codeType) {
    final normalized = codeType.trim().toUpperCase();

    return switch (normalized) {
      'CODE128' => 'CODE128',
      'QR' => 'QR',
      _ => throw ArgumentError.value(
        codeType,
        'codeType',
        'Supported code types are CODE128 and QR.',
      ),
    };
  }

  Future<String> createCode({
    required String businessId,
    required String variantId,
    required String code,
    String codeType = 'CODE128',
    bool isPrimary = false,
  }) async {
    final normalizedBusinessId = businessId.trim();
    final normalizedVariantId = variantId.trim();
    final normalizedCode = code.trim();
    final normalizedCodeType = _normalizeCodeType(codeType);

    if (normalizedBusinessId.isEmpty) {
      throw ArgumentError('Business ID cannot be empty.');
    }

    if (normalizedVariantId.isEmpty) {
      throw ArgumentError('Variant ID cannot be empty.');
    }

    if (normalizedCode.isEmpty || normalizedCode.length > 255) {
      throw ArgumentError('Code must contain between 1 and 255 characters.');
    }

    return _database.transaction<String>(() async {
      final variant =
          await (_database.select(_database.productVariants)..where(
                (table) =>
                    table.businessId.equals(normalizedBusinessId) &
                    table.id.equals(normalizedVariantId),
              ))
              .getSingleOrNull();

      if (variant == null) {
        throw StateError('Product variant does not exist in this business.');
      }

      final existingCode =
          await (_database.select(_database.productCodes)..where(
                (table) =>
                    table.businessId.equals(normalizedBusinessId) &
                    table.code.equals(normalizedCode),
              ))
              .getSingleOrNull();

      if (existingCode != null) {
        throw StateError('This code is already registered in this business.');
      }

      if (isPrimary) {
        await (_database.update(_database.productCodes)..where(
              (table) =>
                  table.businessId.equals(normalizedBusinessId) &
                  table.variantId.equals(normalizedVariantId) &
                  table.isPrimary.equals(true),
            ))
            .write(const ProductCodesCompanion(isPrimary: Value(false)));
      }

      final id = _newId('code');

      await _database
          .into(_database.productCodes)
          .insert(
            ProductCodesCompanion.insert(
              id: id,
              businessId: normalizedBusinessId,
              variantId: normalizedVariantId,
              code: normalizedCode,
              codeType: Value(normalizedCodeType),
              isPrimary: Value(isPrimary),
              createdAt: DateTime.now(),
            ),
          );

      return id;
    });
  }

  Future<ProductCode?> getCodeByValue({
    required String businessId,
    required String code,
  }) async {
    final normalizedBusinessId = businessId.trim();
    final normalizedCode = code.trim();

    if (normalizedBusinessId.isEmpty) {
      throw ArgumentError('Business ID cannot be empty.');
    }

    if (normalizedCode.isEmpty) {
      throw ArgumentError('Code cannot be empty.');
    }

    return (_database.select(_database.productCodes)..where(
          (table) =>
              table.businessId.equals(normalizedBusinessId) &
              table.code.equals(normalizedCode),
        ))
        .getSingleOrNull();
  }

  Future<List<ProductCode>> getVariantCodes({
    required String businessId,
    required String variantId,
  }) async {
    final normalizedBusinessId = businessId.trim();
    final normalizedVariantId = variantId.trim();

    if (normalizedBusinessId.isEmpty) {
      throw ArgumentError('Business ID cannot be empty.');
    }

    if (normalizedVariantId.isEmpty) {
      throw ArgumentError('Variant ID cannot be empty.');
    }

    final codes =
        await (_database.select(_database.productCodes)..where(
              (table) =>
                  table.businessId.equals(normalizedBusinessId) &
                  table.variantId.equals(normalizedVariantId),
            ))
            .get();

    codes.sort((a, b) {
      if (a.isPrimary != b.isPrimary) {
        return a.isPrimary ? -1 : 1;
      }

      final dateComparison = a.createdAt.compareTo(b.createdAt);

      if (dateComparison != 0) {
        return dateComparison;
      }

      return a.id.compareTo(b.id);
    });

    return List.unmodifiable(codes);
  }

  Future<bool> setPrimaryCode({
    required String businessId,
    required String codeId,
  }) async {
    final normalizedBusinessId = businessId.trim();
    final normalizedCodeId = codeId.trim();

    if (normalizedBusinessId.isEmpty) {
      throw ArgumentError('Business ID cannot be empty.');
    }

    if (normalizedCodeId.isEmpty) {
      throw ArgumentError('Code ID cannot be empty.');
    }

    return _database.transaction<bool>(() async {
      final selectedCode =
          await (_database.select(_database.productCodes)..where(
                (table) =>
                    table.businessId.equals(normalizedBusinessId) &
                    table.id.equals(normalizedCodeId),
              ))
              .getSingleOrNull();

      if (selectedCode == null) {
        return false;
      }

      if (selectedCode.isPrimary) {
        return true;
      }

      await (_database.update(_database.productCodes)..where(
            (table) =>
                table.businessId.equals(normalizedBusinessId) &
                table.variantId.equals(selectedCode.variantId) &
                table.isPrimary.equals(true),
          ))
          .write(const ProductCodesCompanion(isPrimary: Value(false)));

      final updatedRows =
          await (_database.update(_database.productCodes)..where(
                (table) =>
                    table.businessId.equals(normalizedBusinessId) &
                    table.id.equals(normalizedCodeId),
              ))
              .write(const ProductCodesCompanion(isPrimary: Value(true)));

      return updatedRows > 0;
    });
  }

  Future<bool> updateCode({
    required String businessId,
    required String codeId,
    required String code,
    String? codeType,
  }) async {
    final normalizedBusinessId = businessId.trim();
    final normalizedCodeId = codeId.trim();
    final normalizedCode = code.trim();
    final normalizedCodeType = codeType == null
        ? null
        : _normalizeCodeType(codeType);

    if (normalizedBusinessId.isEmpty) {
      throw ArgumentError('Business ID cannot be empty.');
    }

    if (normalizedCodeId.isEmpty) {
      throw ArgumentError('Code ID cannot be empty.');
    }

    if (normalizedCode.isEmpty || normalizedCode.length > 255) {
      throw ArgumentError('Code must contain between 1 and 255 characters.');
    }

    return _database.transaction<bool>(() async {
      final existingCode =
          await (_database.select(_database.productCodes)..where(
                (table) =>
                    table.businessId.equals(normalizedBusinessId) &
                    table.id.equals(normalizedCodeId),
              ))
              .getSingleOrNull();

      if (existingCode == null) {
        return false;
      }

      final duplicateCode =
          await (_database.select(_database.productCodes)..where(
                (table) =>
                    table.businessId.equals(normalizedBusinessId) &
                    table.code.equals(normalizedCode) &
                    table.id.equals(normalizedCodeId).not(),
              ))
              .getSingleOrNull();

      if (duplicateCode != null) {
        throw StateError('This code is already registered in this business.');
      }

      final updatedRows =
          await (_database.update(_database.productCodes)..where(
                (table) =>
                    table.businessId.equals(normalizedBusinessId) &
                    table.id.equals(normalizedCodeId),
              ))
              .write(
                ProductCodesCompanion(
                  code: Value(normalizedCode),
                  codeType: normalizedCodeType == null
                      ? const Value.absent()
                      : Value(normalizedCodeType),
                ),
              );

      return updatedRows > 0;
    });
  }

  Future<bool> deleteCode({
    required String businessId,
    required String codeId,
  }) async {
    final normalizedBusinessId = businessId.trim();
    final normalizedCodeId = codeId.trim();

    if (normalizedBusinessId.isEmpty) {
      throw ArgumentError('Business ID cannot be empty.');
    }

    if (normalizedCodeId.isEmpty) {
      throw ArgumentError('Code ID cannot be empty.');
    }

    final deletedRows =
        await (_database.delete(_database.productCodes)..where(
              (table) =>
                  table.businessId.equals(normalizedBusinessId) &
                  table.id.equals(normalizedCodeId),
            ))
            .go();

    return deletedRows > 0;
  }
}
