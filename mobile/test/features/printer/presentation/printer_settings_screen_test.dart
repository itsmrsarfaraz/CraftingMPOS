import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/printer/controllers/printer_settings_controller.dart';
import 'package:crafting_mpos/features/printer/models/printer_device.dart';
import 'package:crafting_mpos/features/printer/presentation/printer_settings_screen.dart';
import 'package:crafting_mpos/features/printer/repositories/drift_printer_settings_repository.dart';
import 'package:crafting_mpos/features/printer/services/printer_configuration_service.dart';
import 'package:crafting_mpos/features/printer/services/printer_service.dart';

import '../repositories/fake_printer_repository.dart';

void main() {
  late AppDatabase database;
  late FakePrinterRepository printerRepository;
  late PrinterService printerService;
  late PrinterSettingsController controller;

  final printer = PrinterDevice(
    name: 'Thermal Printer',
    address: 'AA:BB:CC:DD:EE:FF',
  );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());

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

    printerRepository = FakePrinterRepository();
    printerService = PrinterService(repository: printerRepository);

    final configurationService = PrinterConfigurationService(
      DriftPrinterSettingsRepository(database),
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
    await database.close();
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PrinterSettingsScreen(controller: controller)),
    );

    await tester.pumpAndSettle();
  }

  group('PrinterSettingsScreen', () {
    testWidgets('displays the printer settings screen', (tester) async {
      await pumpScreen(tester);

      expect(find.text('Printer Settings'), findsOneWidget);
      expect(find.text('Manage your printer'), findsOneWidget);
      expect(find.text('Printer connection'), findsOneWidget);
      expect(find.text('Test printing'), findsOneWidget);
    });

    testWidgets('displays discovered paired printers', (tester) async {
      printerRepository.devices = [printer];

      await pumpScreen(tester);

      expect(find.text('Thermal Printer'), findsOneWidget);
      expect(find.text('AA:BB:CC:DD:EE:FF'), findsOneWidget);
    });
  });
}
