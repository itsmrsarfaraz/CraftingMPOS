import '../models/printer_configuration.dart';
import '../repositories/printer_settings_repository.dart';

class PrinterConfigurationService {
  PrinterConfigurationService(this._repository);

  final PrinterSettingsRepository _repository;

  /// Retrieves the saved printer configuration for a device.
  ///
  /// Returns null when the device has no saved configuration.
  Future<PrinterConfiguration?> getConfiguration(String deviceId) async {
    final setting = await _repository.getForDevice(deviceId);

    if (setting == null) {
      return null;
    }

    final paperWidth = PrinterPaperWidth.values.firstWhere(
      (width) => width.name == setting.paperWidth,
      orElse: () => throw StateError(
        'Unsupported saved printer paper width: ${setting.paperWidth}',
      ),
    );

    return PrinterConfiguration(
      printerName: setting.printerName,
      printerAddress: setting.printerAddress,
      paperWidth: paperWidth,
    );
  }

  /// Saves or updates the printer configuration for a device.
  Future<void> saveConfiguration({
    required String deviceId,
    required PrinterConfiguration configuration,
  }) async {
    await _repository.saveForDevice(
      deviceId: deviceId,
      configuration: configuration,
    );
  }

  /// Deletes the saved printer configuration for a device.
  ///
  /// Returns false when no configuration existed.
  Future<bool> deleteConfiguration(String deviceId) {
    return _repository.deleteForDevice(deviceId);
  }
}
