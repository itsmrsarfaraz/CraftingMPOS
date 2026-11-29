import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/printer/controllers/printer_settings_controller.dart';
import 'package:crafting_mpos/features/printer/models/printer_configuration.dart';
import 'package:crafting_mpos/features/printer/models/printer_connection_state.dart';
import 'package:crafting_mpos/features/printer/models/printer_device.dart';
import 'package:crafting_mpos/features/printer/repositories/drift_printer_settings_repository.dart';
import 'package:crafting_mpos/features/printer/services/printer_configuration_service.dart';
import 'package:crafting_mpos/features/printer/services/printer_service.dart';

import '../repositories/fake_printer_repository.dart';

void main() {
  late AppDatabase database;
  late FakePrinterRepository printerRepository;
  late PrinterService printerService;
  late PrinterConfigurationService configurationService;
  late PrinterSettingsController controller;
  late bool databaseClosed;

  final printer = PrinterDevice(
    name: 'Thermal Printer',
    address: 'AA:BB:CC:DD:EE:FF',
  );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    databaseClosed = false;

    final settingsRepository = DriftPrinterSettingsRepository(database);
    configurationService = PrinterConfigurationService(settingsRepository);

    printerRepository = FakePrinterRepository();
    printerService = PrinterService(repository: printerRepository);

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

    controller = PrinterSettingsController(
      printerService: printerService,
      configurationService: configurationService,
      deviceId: 'device-001',
    );
  });

  tearDown(() async {
    controller.dispose();
    await printerService.dispose();

    if (!databaseClosed) {
      await database.close();
    }
  });

  group('PrinterSettingsController initial state', () {
    test('exposes the correct initial state', () {
      expect(controller.connectionState, PrinterConnectionState.disconnected);
      expect(controller.configuration, isNull);
      expect(controller.pairedDevices, isEmpty);
      expect(controller.isBluetoothReady, isFalse);
      expect(controller.isLoading, isFalse);
      expect(controller.isConnected, isFalse);
      expect(controller.errorMessage, isNull);
      expect(controller.connectedDevice, isNull);
    });

    test('loads settings and discovers paired printers', () async {
      printerRepository.devices = [printer];

      await controller.load();

      expect(controller.isBluetoothReady, isTrue);
      expect(controller.pairedDevices, [printer]);
      expect(controller.configuration, isNull);
      expect(controller.isLoading, isFalse);
      expect(controller.errorMessage, isNull);
      expect(printerRepository.permissionCalls, 2);
      expect(printerRepository.bluetoothEnabledCalls, 2);
      expect(printerRepository.pairedDevicesCalls, 1);
    });

    test('loads saved configuration when Bluetooth is unavailable', () async {
      await configurationService.saveConfiguration(
        deviceId: 'device-001',
        configuration: PrinterConfiguration(
          printerName: printer.name,
          printerAddress: printer.address,
          paperWidth: PrinterPaperWidth.mm80,
        ),
      );

      printerRepository.permissionGranted = false;

      await controller.load();

      expect(controller.configuration, isNotNull);
      expect(controller.configuration!.printerName, printer.name);
      expect(controller.configuration!.paperWidth, PrinterPaperWidth.mm80);
      expect(controller.isBluetoothReady, isFalse);
      expect(controller.pairedDevices, isEmpty);
      expect(printerRepository.pairedDevicesCalls, 0);
    });

    group('PrinterSettingsController paired devices', () {
      test('refreshes the paired printer list', () async {
        printerRepository.devices = [printer];

        await controller.refreshPairedDevices();

        expect(controller.isBluetoothReady, isTrue);
        expect(controller.pairedDevices, [printer]);
        expect(controller.errorMessage, isNull);
        expect(printerRepository.permissionCalls, 2);
        expect(printerRepository.pairedDevicesCalls, 1);
      });

      test('clears paired devices when Bluetooth is unavailable', () async {
        printerRepository.devices = [printer];

        await controller.refreshPairedDevices();

        expect(controller.pairedDevices, [printer]);

        printerRepository.bluetoothEnabled = false;

        await controller.refreshPairedDevices();

        expect(controller.isBluetoothReady, isFalse);
        expect(controller.pairedDevices, isEmpty);
        expect(controller.errorMessage, isNull);
        expect(printerRepository.pairedDevicesCalls, 1);
      });

      test('reports errors when paired-device discovery fails', () async {
        printerRepository.pairedDevicesError = Exception(
          'Bluetooth discovery failed',
        );

        await controller.refreshPairedDevices();

        expect(controller.errorMessage, contains('Unable to discover'));
        expect(controller.pairedDevices, isEmpty);
      });
    });
  });

  group('PrinterSettingsController printer selection', () {
    test('selects and persists a paired printer', () async {
      printerRepository.devices = [printer];

      await controller.load();

      final result = await controller.selectPrinter(printer);

      expect(result, isTrue);
      expect(controller.configuration, isNotNull);
      expect(controller.configuration!.printerName, printer.name);
      expect(controller.configuration!.printerAddress, printer.address);
      expect(controller.configuration!.paperWidth, PrinterPaperWidth.mm58);
      expect(controller.errorMessage, isNull);

      final saved = await configurationService.getConfiguration('device-001');

      expect(saved, isNotNull);
      expect(saved!.printerAddress, printer.address);
    });

    test('rejects a printer that is not paired', () async {
      final result = await controller.selectPrinter(printer);

      expect(result, isFalse);
      expect(controller.configuration, isNull);
      expect(controller.errorMessage, contains('paired devices list'));
    });

    test(
      'preserves the configured paper width when selecting a printer',
      () async {
        await configurationService.saveConfiguration(
          deviceId: 'device-001',
          configuration: PrinterConfiguration(
            printerName: 'Old Printer',
            printerAddress: '11:22:33:44:55:66',
            paperWidth: PrinterPaperWidth.mm80,
          ),
        );

        printerRepository.devices = [printer];

        await controller.load();

        final result = await controller.selectPrinter(printer);

        expect(result, isTrue);
        expect(controller.configuration!.paperWidth, PrinterPaperWidth.mm80);
      },
    );
  });

  group('PrinterSettingsController paper width', () {
    test('updates paper width and persists it', () async {
      printerRepository.devices = [printer];

      await controller.load();
      await controller.selectPrinter(printer);

      final result = await controller.setPaperWidth(PrinterPaperWidth.mm80);

      expect(result, isTrue);
      expect(controller.configuration!.paperWidth, PrinterPaperWidth.mm80);

      final saved = await configurationService.getConfiguration('device-001');

      expect(saved, isNotNull);
      expect(saved!.paperWidth, PrinterPaperWidth.mm80);
      expect(controller.errorMessage, isNull);
    });

    test('rejects paper-width changes without a selected printer', () async {
      final result = await controller.setPaperWidth(PrinterPaperWidth.mm80);

      expect(result, isFalse);
      expect(controller.configuration, isNull);
      expect(controller.errorMessage, contains('Select a printer'));
    });

    test(
      'does not change local configuration when persistence fails',
      () async {
        printerRepository.devices = [printer];

        await controller.load();
        await controller.selectPrinter(printer);

        // Closing the database forces the next persistence operation to fail.
        await database.close();

        databaseClosed = true;

        final result = await controller.setPaperWidth(PrinterPaperWidth.mm80);

        expect(result, isFalse);
        expect(controller.configuration!.paperWidth, PrinterPaperWidth.mm58);
        expect(
          controller.errorMessage,
          contains('Unable to update paper width'),
        );
      },
    );
  });
}
