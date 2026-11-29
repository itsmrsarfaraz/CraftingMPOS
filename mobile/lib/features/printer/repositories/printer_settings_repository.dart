import '../../../core/database/app_database.dart';
import '../models/printer_configuration.dart';

abstract interface class PrinterSettingsRepository {
  /// Returns the saved printer configuration for a POS device.
  Future<PrinterSetting?> getForDevice(String deviceId);

  /// Inserts or updates the preferred printer for a POS device.
  Future<PrinterSetting> saveForDevice({
    required String deviceId,
    required PrinterConfiguration configuration,
  });

  /// Deletes the saved printer configuration for a POS device.
  ///
  /// Returns true when a configuration was deleted.
  Future<bool> deleteForDevice(String deviceId);
}
