import 'package:drift/drift.dart';

import 'devices.dart';

@TableIndex(
  name: 'printer_settings_device_id_unique',
  columns: {#deviceId},
  unique: true,
)
class PrinterSettings extends Table {
  TextColumn get id => text()();

  TextColumn get deviceId =>
      text().references(Devices, #id, onDelete: KeyAction.cascade)();

  TextColumn get printerName => text().withLength(min: 1, max: 150)();

  TextColumn get printerAddress => text().withLength(min: 17, max: 17)();

  TextColumn get paperWidth =>
      text().withDefault(const Constant('mm58'))();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}