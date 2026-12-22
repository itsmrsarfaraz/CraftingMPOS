class ProductVariantInput {
  const ProductVariantInput({
    required this.name,
    required this.costPrice,
    required this.sellingPrice,
    this.sku,
    this.attributes,
    this.unit = 'piece',
    this.trackStock = true,
  });

  final String name;
  final int costPrice;
  final int sellingPrice;
  final String? sku;
  final String? attributes;
  final String unit;
  final bool trackStock;
}
