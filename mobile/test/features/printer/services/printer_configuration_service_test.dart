import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/printer/models/printer_configuration.dart';
import 'package:crafting_mpos/features/printer/repositories/drift_printer_settings_repository.dart';
import 'package:crafting_mpos/features/printer/services/printer_configuration_service.dart';

void main() {
  late AppDatabase database;
  late PrinterConfigurationService service;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());

    final repository = DriftPrinterSettingsRepository(database);
    service = PrinterConfigurationService(repository);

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

  group('PrinterConfigurationService', () {
    test('Returns null when no configuration exists', () async {
      final result = await service.getConfiguration('device-001');

      expect(result, isNull);
    });

    test('Saves and retrieves a 58mm printer configuration', () async {
      final configuration = createConfiguration();

      await service.saveConfiguration(
        deviceId: 'device-001',
        configuration: configuration,
      );

      final retrieved = await service.getConfiguration('device-001');

      expect(retrieved, isNotNull);
      expect(retrieved!.printerName, 'Thermal Printer');
      expect(retrieved.printerAddress, 'AA:BB:CC:DD:EE:FF');
      expect(retrieved.paperWidth, PrinterPaperWidth.mm58);
      expect(retrieved.capabilityProfileName, 'default');
    });

    test('Saves and retrieves an 80mm printer configuration', () async {
      await service.saveConfiguration(
        deviceId: 'device-001',
        configuration: createConfiguration(paperWidth: PrinterPaperWidth.mm80),
      );

      final retrieved = await service.getConfiguration('device-001');

      expect(retrieved, isNotNull);
      expect(retrieved!.paperWidth, PrinterPaperWidth.mm80);
    });

    test('Updates an existing printer configuration', () async {
      await service.saveConfiguration(
        deviceId: 'device-001',
        configuration: createConfiguration(),
      );

      await service.saveConfiguration(
        deviceId: 'device-001',
        configuration: createConfiguration(
          name: 'Updated Printer',
          address: '11:22:33:44:55:66',
          paperWidth: PrinterPaperWidth.mm80,
        ),
      );

      final retrieved = await service.getConfiguration('device-001');

      expect(retrieved, isNotNull);
      expect(retrieved!.printerName, 'Updated Printer');
      expect(retrieved.printerAddress, '11:22:33:44:55:66');
      expect(retrieved.paperWidth, PrinterPaperWidth.mm80);

      final records = await database.select(database.printerSettings).get();
      expect(records, hasLength(1));
    });

    test('Deletes an existing configuration', () async {
      await service.saveConfiguration(
        deviceId: 'device-001',
        configuration: createConfiguration(),
      );

      final deleted = await service.deleteConfiguration('device-001');

      expect(deleted, isTrue);
      expect(await service.getConfiguration('device-001'), isNull);
    });

    test('Returns false when deleting a nonexistent configuration', () async {
      final deleted = await service.deleteConfiguration('device-001');

      expect(deleted, isFalse);
    });

    test('Rejects unsupported saved paper width', () async {
      await database
          .into(database.printerSettings)
          .insert(
            PrinterSettingsCompanion.insert(
              id: 'printer-setting-invalid',
              deviceId: 'device-001',
              printerName: 'Thermal Printer',
              printerAddress: 'AA:BB:CC:DD:EE:FF',
              paperWidth: const Value('mm100'),
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          );

      await expectLater(
        service.getConfiguration('device-001'),
        throwsStateError,
      );
    });

    test('Rejects an empty device ID when retrieving configuration', () async {
      await expectLater(service.getConfiguration('  '), throwsArgumentError);
    });

    test('Rejects an empty device ID when saving configuration', () async {
      await expectLater(
        service.saveConfiguration(
          deviceId: '  ',
          configuration: createConfiguration(),
        ),
        throwsArgumentError,
      );
    });

    test('Rejects an empty device ID when deleting configuration', () async {
      await expectLater(service.deleteConfiguration('  '), throwsArgumentError);
    });
  });
}
