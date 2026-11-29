import 'dart:math';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import 'printer_settings_repository.dart';
import '../models/printer_configuration.dart';

class DriftPrinterSettingsRepository implements PrinterSettingsRepository {
  DriftPrinterSettingsRepository(this._database);

  final AppDatabase _database;

  @override
  Future<PrinterSetting?> getForDevice(String deviceId) async {
    final normalizedDeviceId = deviceId.trim();

    if (normalizedDeviceId.isEmpty) {
      throw ArgumentError.value(
        deviceId,
        'deviceId',
        'Device ID cannot be empty.',
      );
    }

    return (_database.select(_database.printerSettings)
          ..where((table) => table.deviceId.equals(normalizedDeviceId)))
        .getSingleOrNull();
  }

  @override
  Future<PrinterSetting> saveForDevice({
    required String deviceId,
    required PrinterConfiguration configuration,
  }) async {
    final normalizedDeviceId = deviceId.trim();

    if (normalizedDeviceId.isEmpty) {
      throw ArgumentError.value(
        deviceId,
        'deviceId',
        'Device ID cannot be empty.',
      );
    }

    return _database.transaction(() async {
      final existing =
          await (_database.select(_database.printerSettings)
                ..where((table) => table.deviceId.equals(normalizedDeviceId)))
              .getSingleOrNull();

      final now = DateTime.now();

      if (existing != null) {
        final nextUpdatedAt = existing.updatedAt.add(
          const Duration(seconds: 1),
        );

        final updatedAt = now.isAfter(nextUpdatedAt) ? now : nextUpdatedAt;

        await (_database.update(
          _database.printerSettings,
        )..where((table) => table.deviceId.equals(normalizedDeviceId))).write(
          PrinterSettingsCompanion(
            printerName: Value(configuration.printerName),
            printerAddress: Value(configuration.printerAddress),
            paperWidth: Value(configuration.paperWidth.name),
            updatedAt: Value(updatedAt),
          ),
        );

        return (await (_database.select(_database.printerSettings)
              ..where((table) => table.deviceId.equals(normalizedDeviceId)))
            .getSingle());
      }

      final setting = PrinterSettingsCompanion.insert(
        id: _newId(),
        deviceId: normalizedDeviceId,
        printerName: configuration.printerName,
        printerAddress: configuration.printerAddress,
        paperWidth: Value(configuration.paperWidth.name),
        createdAt: now,
        updatedAt: now,
      );

      await _database.into(_database.printerSettings).insert(setting);

      return (await (_database.select(_database.printerSettings)
            ..where((table) => table.deviceId.equals(normalizedDeviceId)))
          .getSingle());
    });
  }

  @override
  Future<bool> deleteForDevice(String deviceId) async {
    final normalizedDeviceId = deviceId.trim();

    if (normalizedDeviceId.isEmpty) {
      throw ArgumentError.value(
        deviceId,
        'deviceId',
        'Device ID cannot be empty.',
      );
    }

    final deletedCount = await (_database.delete(
      _database.printerSettings,
    )..where((table) => table.deviceId.equals(normalizedDeviceId))).go();

    return deletedCount > 0;
  }

  static String _newId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));

    final value = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();

    return 'printer-setting-$value';
  }

  static final Random _random = Random.secure();
}
