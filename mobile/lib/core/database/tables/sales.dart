import 'package:drift/drift.dart';

import 'business_settings.dart';
import 'users.dart';
// ignore: unused_import
import 'branches.dart';

@TableIndex(
  name: 'sales_business_receipt_unique',
  columns: {#businessId, #receiptNumber},
  unique: true,
)
@TableIndex(
  name: 'sales_business_branch_created_index',
  columns: {#businessId, #branchId, #createdAt},
)
@TableIndex(
  name: 'sales_business_id_id_unique',
  columns: {#businessId, #id},
  unique: true,
)
class Sales extends Table {
  TextColumn get id => text()();

  TextColumn get businessId =>
      text().references(BusinessSettings, #id, onDelete: KeyAction.cascade)();

  TextColumn get branchId => text()();

  TextColumn get cashierUserId =>
      text().references(Users, #id, onDelete: KeyAction.restrict)();

  TextColumn get receiptNumber => text().withLength(min: 1, max: 50)();

  TextColumn get status => text().withDefault(const Constant('completed'))();

  IntColumn get subtotalPaisa => integer()();

  IntColumn get discountPaisa => integer().withDefault(const Constant(0))();

  IntColumn get taxPaisa => integer().withDefault(const Constant(0))();

  IntColumn get grandTotalPaisa => integer()();

  IntColumn get amountPaidPaisa => integer()();

  IntColumn get changePaisa => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (business_id, branch_id) '
        'REFERENCES branches (business_id, id) '
        'ON DELETE RESTRICT',
    'CHECK (status IN ('
        "'completed', 'voided', 'partially_refunded', 'refunded'"
        '))',
    'CHECK (subtotal_paisa >= 0)',
    'CHECK (discount_paisa >= 0)',
    'CHECK (tax_paisa >= 0)',
    'CHECK (grand_total_paisa >= 0)',
    'CHECK (amount_paid_paisa >= grand_total_paisa)',
    'CHECK (change_paisa >= 0)',
    'CHECK (discount_paisa <= subtotal_paisa)',
    'CHECK (grand_total_paisa = '
        'subtotal_paisa - discount_paisa + tax_paisa)',
    'CHECK (change_paisa = amount_paid_paisa - grand_total_paisa)',
  ];
}
