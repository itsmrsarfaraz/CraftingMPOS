import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../models/pos_catalog_item.dart';

class PosCatalogService {
  PosCatalogService(this._database);

  final AppDatabase _database;

  /// Returns active sellable variants for an active branch.
  ///
  /// Each result represents one product variant.
  /// Tracked variants without a stock record have zero available stock.
  /// Untracked variants have null available stock.
  Future<List<PosCatalogItem>> getCatalog({
    required String businessId,
    required String branchId,
    String? search,
    int limit = 30,
    int offset = 0,
  }) async {
    final normalizedBusinessId = businessId.trim();
    final normalizedBranchId = branchId.trim();
    final normalizedSearch = search?.trim();

    if (normalizedBusinessId.isEmpty) {
      throw ArgumentError.value(
        businessId,
        'businessId',
        'Business ID cannot be empty.',
      );
    }

    if (normalizedBranchId.isEmpty) {
      throw ArgumentError.value(
        branchId,
        'branchId',
        'Branch ID cannot be empty.',
      );
    }

    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(
        limit,
        'limit',
        'Limit must be between 1 and 100.',
      );
    }

    if (offset < 0) {
      throw ArgumentError.value(offset, 'offset', 'Offset cannot be negative.');
    }

    final branch =
        await (_database.select(_database.branches)..where(
              (table) =>
                  table.id.equals(normalizedBranchId) &
                  table.businessId.equals(normalizedBusinessId) &
                  table.isActive.equals(true),
            ))
            .getSingleOrNull();

    if (branch == null) {
      throw StateError(
        'Branch does not exist, is inactive, or belongs to another business.',
      );
    }

    final products = _database.products;
    final variants = _database.productVariants;
    final stocks = _database.branchStocks;

    final query = _database.select(products).join([
      innerJoin(
        variants,
        variants.productId.equalsExp(products.id) &
            variants.businessId.equalsExp(products.businessId),
      ),
      leftOuterJoin(
        stocks,
        stocks.variantId.equalsExp(variants.id) &
            stocks.businessId.equals(normalizedBusinessId) &
            stocks.branchId.equals(normalizedBranchId),
      ),
    ]);

    query.where(
      products.businessId.equals(normalizedBusinessId) &
          products.isActive.equals(true) &
          variants.businessId.equals(normalizedBusinessId) &
          variants.isActive.equals(true),
    );

    if (normalizedSearch != null && normalizedSearch.isNotEmpty) {
      final pattern = '%$normalizedSearch%';

      query.where(
        products.name.like(pattern) |
            variants.name.like(pattern) |
            variants.sku.like(pattern),
      );
    }

    query
      ..orderBy([
        OrderingTerm.asc(products.name),
        OrderingTerm.asc(variants.name),
        OrderingTerm.asc(variants.id),
      ])
      ..limit(limit, offset: offset);

    final rows = await query.get();

    return List.unmodifiable(
      rows.map((row) {
        final product = row.readTable(products);
        final variant = row.readTable(variants);
        final stock = row.readTableOrNull(stocks);

        return PosCatalogItem(
          productId: product.id,
          productName: product.name,
          imagePath: product.imagePath,
          variantId: variant.id,
          variantName: variant.name,
          sku: variant.sku,
          sellingPricePaisa: variant.sellingPrice,
          unit: variant.unit,
          trackStock: variant.trackStock,
          availableStockMilliunits: variant.trackStock
              ? stock?.quantityMilliunits ?? 0
              : null,
        );
      }),
    );
  }
}
