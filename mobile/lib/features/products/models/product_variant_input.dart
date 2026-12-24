class ProductVariantInput {
  const ProductVariantInput({
    required this.name,
    required this.costPrice,
    required this.sellingPrice,
    this.sku,
    this.attributes,
    this.unit = 'piece',
    this.trackStock = true,
    this.initialStockMilliunits = 0,
  });

  final String name;
  final int costPrice;
  final int sellingPrice;
  final String? sku;
  final String? attributes;
  final String unit;
  final bool trackStock;

  /// Initial stock in milliunits. 1,000 milliunits = 1 unit.
  final int initialStockMilliunits;
}
