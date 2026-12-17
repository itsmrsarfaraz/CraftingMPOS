import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/pos/services/pos_catalog_service.dart';

void main() {
  late AppDatabase database;
  late PosCatalogService service;

  const businessId = 'business-001';
  const branchId = 'branch-001';
  const productId = 'product-001';
  const variantId = 'variant-001';

  final now = DateTime.utc(2026, 12, 17);

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    service = PosCatalogService(database);
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> createBusiness({
    String id = businessId,
    String name = 'Test Business',
  }) async {
    await database.createBusinessSettings(
      BusinessSettingsCompanion.insert(
        id: id,
        businessName: name,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> createBranch({
    String id = branchId,
    String ownerBusinessId = businessId,
    String name = 'Main Branch',
    bool isActive = true,
    String code = 'MAIN',
  }) async {
    await database.createBranch(
      BranchesCompanion.insert(
        id: id,
        businessId: ownerBusinessId,
        name: name,
        code: code,
        isActive: Value(isActive),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> createProduct({
    String id = productId,
    String ownerBusinessId = businessId,
    String name = 'Test Product',
    bool isActive = true,
    String? imagePath,
  }) async {
    await database
        .into(database.products)
        .insert(
          ProductsCompanion.insert(
            id: id,
            businessId: ownerBusinessId,
            name: name,
            imagePath: Value(imagePath),
            isActive: Value(isActive),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> createVariant({
    String id = variantId,
    String ownerBusinessId = businessId,
    String ownerProductId = productId,
    String name = 'Default',
    String? sku = 'TEST-SKU',
    int sellingPrice = 15000,
    String unit = 'piece',
    bool trackStock = true,
    bool isActive = true,
  }) async {
    await database
        .into(database.productVariants)
        .insert(
          ProductVariantsCompanion.insert(
            id: id,
            businessId: ownerBusinessId,
            productId: ownerProductId,
            name: name,
            sku: Value(sku),
            costPrice: 10000,
            sellingPrice: sellingPrice,
            unit: Value(unit),
            trackStock: Value(trackStock),
            isActive: Value(isActive),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> createStock({
    String id = 'stock-001',
    String ownerBusinessId = businessId,
    String ownerBranchId = branchId,
    String ownerVariantId = variantId,
    int quantity = 5000,
  }) async {
    await database
        .into(database.branchStocks)
        .insert(
          BranchStocksCompanion.insert(
            id: id,
            businessId: ownerBusinessId,
            branchId: ownerBranchId,
            variantId: ownerVariantId,
            quantityMilliunits: Value(quantity),
            updatedAt: now,
          ),
        );
  }

  Future<void> createFixture({
    bool trackStock = true,
    bool includeStock = true,
    int initialStock = 5000,
    bool productActive = true,
    bool variantActive = true,
  }) async {
    await createBusiness();
    await createBranch();

    await createProduct(isActive: productActive);
    await createVariant(trackStock: trackStock, isActive: variantActive);

    if (includeStock) {
      await createStock(quantity: initialStock);
    }
  }

  group('PosCatalogService', () {
    test('Returns active variant with correct branch stock', () async {
      await createFixture();

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
      );

      expect(result, hasLength(1));

      final item = result.single;

      expect(item.productId, productId);
      expect(item.productName, 'Test Product');
      expect(item.variantId, variantId);
      expect(item.variantName, 'Default');
      expect(item.sku, 'TEST-SKU');
      expect(item.sellingPricePaisa, 15000);
      expect(item.unit, 'piece');
      expect(item.trackStock, isTrue);
      expect(item.availableStockMilliunits, 5000);
      expect(item.isOutOfStock, isFalse);
    });

    test('Returns null stock for untracked variant', () async {
      await createFixture(trackStock: false);

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
      );

      expect(result.single.trackStock, isFalse);
      expect(result.single.availableStockMilliunits, isNull);
      expect(result.single.isOutOfStock, isFalse);
    });

    test('Returns zero stock when tracked stock record is missing', () async {
      await createFixture(includeStock: false);

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
      );

      expect(result.single.trackStock, isTrue);
      expect(result.single.availableStockMilliunits, 0);
      expect(result.single.isOutOfStock, isTrue);
    });

    test('Returns out of stock when quantity is zero', () async {
      await createFixture(initialStock: 0);

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
      );

      expect(result.single.availableStockMilliunits, 0);
      expect(result.single.isOutOfStock, isTrue);
    });

    test('Excludes inactive products', () async {
      await createFixture(productActive: false);

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
      );

      expect(result, isEmpty);
    });

    test('Excludes inactive variants', () async {
      await createFixture(variantActive: false);

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
      );

      expect(result, isEmpty);
    });

    test('Rejects inactive branch', () async {
      await createBusiness();
      await createBranch(isActive: false);
      await createProduct();
      await createVariant();
      await createStock();

      expect(
        () => service.getCatalog(businessId: businessId, branchId: branchId),
        throwsA(isA<StateError>()),
      );
    });

    test('Rejects branch belonging to another business', () async {
      await createBusiness();
      await createBusiness(id: 'business-002', name: 'Other Business');
      await createBranch(ownerBusinessId: 'business-002');

      expect(
        () => service.getCatalog(businessId: businessId, branchId: branchId),
        throwsA(isA<StateError>()),
      );
    });

    test('Rejects empty business ID', () async {
      expect(
        () => service.getCatalog(businessId: ' ', branchId: branchId),
        throwsArgumentError,
      );
    });

    test('Rejects empty branch ID', () async {
      expect(
        () => service.getCatalog(businessId: businessId, branchId: ' '),
        throwsArgumentError,
      );
    });

    test('Rejects invalid pagination values', () async {
      await createFixture();

      expect(
        () => service.getCatalog(
          businessId: businessId,
          branchId: branchId,
          limit: 0,
        ),
        throwsArgumentError,
      );

      expect(
        () => service.getCatalog(
          businessId: businessId,
          branchId: branchId,
          limit: 101,
        ),
        throwsArgumentError,
      );

      expect(
        () => service.getCatalog(
          businessId: businessId,
          branchId: branchId,
          offset: -1,
        ),
        throwsArgumentError,
      );
    });

    test('Searches product name', () async {
      await createFixture();

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
        search: 'Test Product',
      );

      expect(result, hasLength(1));
    });

    test('Searches variant name', () async {
      await createFixture();

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
        search: 'Default',
      );

      expect(result, hasLength(1));
    });

    test('Searches SKU', () async {
      await createFixture();

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
        search: 'TEST-SKU',
      );

      expect(result, hasLength(1));
    });

    test('Returns empty result for unmatched search', () async {
      await createFixture();

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
        search: 'nonexistent',
      );

      expect(result, isEmpty);
    });

    test('Returns variants from multiple products', () async {
      await createFixture();

      await createProduct(id: 'product-002', name: 'Second Product');

      await createVariant(
        id: 'variant-002',
        ownerProductId: 'product-002',
        name: 'Large',
        sku: 'SECOND-SKU',
      );

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
      );

      expect(result, hasLength(2));
      expect(result.map((item) => item.variantId).toSet(), {
        'variant-001',
        'variant-002',
      });
    });

    test('Applies pagination without duplicate variants', () async {
      await createFixture();

      await createProduct(id: 'product-002', name: 'Second Product');

      await createVariant(
        id: 'variant-002',
        ownerProductId: 'product-002',
        name: 'Large',
        sku: 'SECOND-SKU',
      );

      final firstPage = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
        limit: 1,
      );

      final secondPage = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
        limit: 1,
        offset: 1,
      );

      expect(firstPage, hasLength(1));
      expect(secondPage, hasLength(1));
      expect(firstPage.single.variantId, isNot(secondPage.single.variantId));
    });

    test('Returns results as an unmodifiable list', () async {
      await createFixture();

      final result = await service.getCatalog(
        businessId: businessId,
        branchId: branchId,
      );

      expect(() => result.add(result.single), throwsUnsupportedError);
    });
  });
}
