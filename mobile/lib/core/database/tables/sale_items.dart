import 'package:drift/drift.dart';

// ignore: unused_import
import 'sales.dart';

@TableIndex(
  name: 'sale_items_business_sale_index',
  columns: {#businessId, #saleId},
)
@TableIndex(
  name: 'sale_items_business_variant_index',
  columns: {#businessId, #variantId},
)
class SaleItems extends Table {
  TextColumn get id => text()();

  TextColumn get businessId => text()();

  TextColumn get saleId => text()();

  // Historical references only; no product/variant FK.
  // This preserves sales history independently of catalog changes.
  TextColumn get productId => text()();

  TextColumn get variantId => text()();

  TextColumn get productName => text().withLength(min: 1, max: 200)();

  TextColumn get variantName => text().withLength(min: 1, max: 200)();

  TextColumn get sku => text().nullable().withLength(max: 100)();

  TextColumn get unit => text().withLength(min: 1, max: 30)();

  // All quantities are stored in milliunits.
  IntColumn get quantityMilliunits => integer()();

  // All monetary values are stored in paisa.
  IntColumn get unitPricePaisa => integer()();

  IntColumn get discountPaisa => integer().withDefault(const Constant(0))();

  IntColumn get lineTotalPaisa => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (business_id, sale_id) '
        'REFERENCES sales (business_id, id) '
        'ON DELETE RESTRICT',
    'CHECK (quantity_milliunits > 0)',
    'CHECK (unit_price_paisa >= 0)',
    'CHECK (discount_paisa >= 0)',
    'CHECK (line_total_paisa >= 0)',
  ];
}
