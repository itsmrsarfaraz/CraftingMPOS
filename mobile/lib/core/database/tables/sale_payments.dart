import 'package:drift/drift.dart';

// ignore: unused_import
import 'sales.dart';

@TableIndex(
  name: 'sale_payments_business_sale_index',
  columns: {#businessId, #saleId},
)
class SalePayments extends Table {
  TextColumn get id => text()();

  TextColumn get businessId => text()();

  TextColumn get saleId => text()();

  TextColumn get paymentMethod => text().withDefault(const Constant('cash'))();

  IntColumn get amountPaisa => integer()();

  TextColumn get referenceNumber => text().nullable().withLength(max: 100)();

  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (business_id, sale_id) '
        'REFERENCES sales (business_id, id) '
        'ON DELETE RESTRICT',
    "CHECK (payment_method IN ('cash', 'card', 'bank', 'other'))",
    'CHECK (amount_paisa > 0)',
  ];
}
