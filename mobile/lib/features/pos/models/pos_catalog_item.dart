class PosCatalogItem {
  const PosCatalogItem({
    required this.productId,
    required this.productName,
    required this.imagePath,
    required this.variantId,
    required this.variantName,
    required this.sku,
    required this.sellingPricePaisa,
    required this.unit,
    required this.trackStock,
    required this.availableStockMilliunits,
  });

  final String productId;
  final String productName;
  final String? imagePath;

  final String variantId;
  final String variantName;
  final String? sku;

  /// Stored in paisa.
  final int sellingPricePaisa;

  final String unit;
  final bool trackStock;

  /// Null means stock is not tracked.
  /// Zero means the tracked variant has no available stock.
  final int? availableStockMilliunits;

  bool get isOutOfStock => trackStock && (availableStockMilliunits ?? 0) <= 0;
}
