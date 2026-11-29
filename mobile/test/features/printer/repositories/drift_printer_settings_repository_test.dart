import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/printer/models/printer_configuration.dart';
import 'package:crafting_mpos/features/printer/repositories/drift_printer_settings_repository.dart';

void main() {
  late AppDatabase database;
  late DriftPrinterSettingsRepository repository;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftPrinterSettingsRepository(database);

    final now = DateTime.now();

    await database.createBusinessSettings(
      BusinessSettingsCompanion.insert(
        id: 'business-001',
        businessName: 'Test Business',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await database.createDevice(
      DevicesCompanion.insert(
        id: 'device-001',
        businessId: 'business-001',
        deviceName: 'Main Counter',
        deviceIdentifier: 'android-device-001',
        publicKey: 'test-public-key',
        registeredAt: now,
        createdAt: now,
        updatedAt: now,
      ),
    );
  });

  tearDown(() async {
    await database.close();
  });

  PrinterConfiguration createConfiguration({
    String name = 'Thermal Printer',
    String address = 'AA:BB:CC:DD:EE:FF',
    PrinterPaperWidth paperWidth = PrinterPaperWidth.mm58,
  }) {
    return PrinterConfiguration(
      printerName: name,
      printerAddress: address,
      paperWidth: paperWidth,
    );
  }

  group('DriftPrinterSettingsRepository', () {
    test('Returns null when a device has no saved configuration', () async {
      final result = await repository.getForDevice('device-001');

      expect(result, isNull);
    });

    test('Saves and retrieves a printer configuration', () async {
      final configuration = createConfiguration();

      final saved = await repository.saveForDevice(
        deviceId: 'device-001',
        configuration: configuration,
      );

      final retrieved = await repository.getForDevice('device-001');

      expect(retrieved, isNotNull);
      expect(saved.id, retrieved!.id);
      expect(retrieved.deviceId, 'device-001');
      expect(retrieved.printerName, 'Thermal Printer');
      expect(retrieved.printerAddress, 'AA:BB:CC:DD:EE:FF');
      expect(retrieved.paperWidth, 'mm58');
      expect(retrieved.createdAt, retrieved.updatedAt);
    });

    test(
      'Updates existing configuration without changing its identity',
      () async {
        final original = await repository.saveForDevice(
          deviceId: 'device-001',
          configuration: createConfiguration(),
        );

        final updated = await repository.saveForDevice(
          deviceId: 'device-001',
          configuration: createConfiguration(
            name: 'Updated Printer',
            address: '11:22:33:44:55:66',
            paperWidth: PrinterPaperWidth.mm80,
          ),
        );

        expect(updated.id, original.id);
        expect(updated.createdAt, original.createdAt);
        expect(updated.updatedAt.isAfter(original.updatedAt), isTrue);
        expect(updated.printerName, 'Updated Printer');
        expect(updated.printerAddress, '11:22:33:44:55:66');
        expect(updated.paperWidth, 'mm80');

        final allSettings = await database
            .select(database.printerSettings)
            .get();

        expect(allSettings, hasLength(1));
      },
    );

    test('Deletes saved configuration', () async {
      await repository.saveForDevice(
        deviceId: 'device-001',
        configuration: createConfiguration(),
      );

      final deleted = await repository.deleteForDevice('device-001');

      expect(deleted, isTrue);
      expect(await repository.getForDevice('device-001'), isNull);
    });

    test('Returns false when deleting a nonexistent configuration', () async {
      final deleted = await repository.deleteForDevice('device-001');

      expect(deleted, isFalse);
    });

    test('Rejects empty device ID when retrieving configuration', () async {
      expect(() => repository.getForDevice('  '), throwsArgumentError);
    });

    test('Rejects empty device ID when saving configuration', () async {
      expect(
        () => repository.saveForDevice(
          deviceId: '  ',
          configuration: createConfiguration(),
        ),
        throwsArgumentError,
      );
    });

    test('Rejects empty device ID when deleting configuration', () async {
      expect(() => repository.deleteForDevice('  '), throwsArgumentError);
    });

    test('Rejects saving configuration for an unregistered device', () async {
      await expectLater(
        repository.saveForDevice(
          deviceId: 'unknown-device',
          configuration: createConfiguration(),
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
}
