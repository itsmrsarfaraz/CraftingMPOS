import 'package:drift/drift.dart';

class LicenseActivations extends Table {
  TextColumn get id => text()();

  TextColumn get licenseId => text().withLength(min: 8, max: 80)();

  TextColumn get keyId => text().withLength(min: 1, max: 40)();

  TextColumn get businessName => text().withLength(min: 2, max: 150)();

  /// Original signed activation code, retained for offline verification.
  TextColumn get signedLicenseCode => text().withLength(min: 1, max: 4096)();

  IntColumn get licenseVersion => integer()();

  DateTimeColumn get issuedAt => dateTime()();

  TextColumn get plan => text()();

  /// Null means unlimited registered devices.
  IntColumn get maxDevices => integer().nullable()();

  DateTimeColumn get activatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {licenseId},
  ];
}
