// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/printer_configuration.dart';
import '../models/printer_connection_state.dart';
import '../models/printer_device.dart';
import '../services/printer_configuration_service.dart';
import '../services/printer_service.dart';

class PrinterSettingsController extends ChangeNotifier {
  PrinterSettingsController({
    required PrinterService printerService,
    required PrinterConfigurationService configurationService,
    required String deviceId,
  }) : _printerService = printerService,
       _configurationService = configurationService,
       _deviceId = deviceId {
    _connectionState = _printerService.state;

    _connectionSubscription = _printerService.stateChanges.listen(
      _handleConnectionStateChanged,
    );
  }

  final PrinterService _printerService;
  final PrinterConfigurationService _configurationService;
  final String _deviceId;

  StreamSubscription<PrinterConnectionState>? _connectionSubscription;

  PrinterConnectionState _connectionState = PrinterConnectionState.disconnected;

  PrinterConfiguration? _configuration;
  List<PrinterDevice> _pairedDevices = const [];

  bool _isBluetoothReady = false;
  bool _isLoading = false;
  bool _isDisposed = false;
  String? _errorMessage;

  PrinterConnectionState get connectionState => _connectionState;

  PrinterConfiguration? get configuration => _configuration;

  List<PrinterDevice> get pairedDevices =>
      List<PrinterDevice>.unmodifiable(_pairedDevices);

  bool get isBluetoothReady => _isBluetoothReady;

  bool get isLoading => _isLoading;

  bool get isConnected => _connectionState == PrinterConnectionState.connected;

  String? get errorMessage => _errorMessage;

  PrinterDevice? get connectedDevice => _printerService.connectedDevice;

  /// Loads saved printer configuration and checks Bluetooth availability.
  Future<void> load() async {
    if (_isDisposed || _isLoading) {
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _configuration = await _configurationService.getConfiguration(_deviceId);

      _isBluetoothReady = await _printerService.prepare();

      if (_isBluetoothReady) {
        _pairedDevices = await _printerService.getPairedDevices();
      } else {
        _pairedDevices = const [];
      }
    } catch (error) {
      _errorMessage = 'Unable to load printer settings: $error';
    } finally {
      _isLoading = false;

      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  /// Refreshes Bluetooth readiness and paired printer devices.
  Future<void> refreshPairedDevices() async {
    if (_isDisposed || _isLoading) {
      return;
    }

    _errorMessage = null;
    notifyListeners();

    try {
      _isBluetoothReady = await _printerService.prepare();

      if (_isBluetoothReady) {
        _pairedDevices = await _printerService.getPairedDevices();
      } else {
        _pairedDevices = const [];
      }
    } catch (error) {
      _errorMessage = 'Unable to discover paired printers: $error';
    }

    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Selects a paired printer and persists it for this POS device.
  Future<bool> selectPrinter(PrinterDevice device) async {
    if (_isDisposed) {
      return false;
    }

    _errorMessage = null;

    final isPaired = _pairedDevices.any(
      (pairedDevice) => pairedDevice.address == device.address,
    );

    if (!isPaired) {
      _errorMessage = 'Select a printer from the paired devices list.';
      notifyListeners();
      return false;
    }

    final configuration = PrinterConfiguration(
      printerName: device.name,
      printerAddress: device.address,
      paperWidth: _configuration?.paperWidth ?? PrinterPaperWidth.mm58,
    );

    try {
      await _configurationService.saveConfiguration(
        deviceId: _deviceId,
        configuration: configuration,
      );

      if (_isDisposed) {
        return false;
      }

      _configuration = configuration;
      notifyListeners();

      return true;
    } catch (error) {
      _errorMessage = 'Unable to save printer configuration: $error';
      notifyListeners();
      return false;
    }
  }

  /// Changes the paper width of the selected printer and persists it.
  Future<bool> setPaperWidth(PrinterPaperWidth paperWidth) async {
    if (_isDisposed) {
      return false;
    }

    final currentConfiguration = _configuration;

    if (currentConfiguration == null) {
      _errorMessage = 'Select a printer before configuring paper width.';
      notifyListeners();
      return false;
    }

    _errorMessage = null;

    final updatedConfiguration = PrinterConfiguration(
      printerName: currentConfiguration.printerName,
      printerAddress: currentConfiguration.printerAddress,
      paperWidth: paperWidth,
      capabilityProfileName: currentConfiguration.capabilityProfileName,
    );

    try {
      await _configurationService.saveConfiguration(
        deviceId: _deviceId,
        configuration: updatedConfiguration,
      );

      if (_isDisposed) {
        return false;
      }

      _configuration = updatedConfiguration;
      notifyListeners();

      return true;
    } catch (error) {
      _errorMessage = 'Unable to update paper width: $error';
      notifyListeners();
      return false;
    }
  }

  /// Connects to the currently selected printer.
  Future<bool> connect() async {
    if (_isDisposed) {
      return false;
    }

    final configuration = _configuration;

    if (configuration == null) {
      _errorMessage = 'Select a printer before connecting.';
      notifyListeners();
      return false;
    }

    _errorMessage = null;
    notifyListeners();

    try {
      final device = PrinterDevice(
        name: configuration.printerName,
        address: configuration.printerAddress,
      );

      final connected = await _printerService.connect(device);

      if (_isDisposed) {
        return false;
      }

      if (!connected) {
        _errorMessage = 'Unable to connect to the selected printer.';
        notifyListeners();
      }

      return connected;
    } catch (error) {
      if (!_isDisposed) {
        _errorMessage = 'Printer connection failed: $error';
        notifyListeners();
      }

      return false;
    }
  }

  /// Disconnects from the currently connected printer.
  Future<bool> disconnect() async {
    if (_isDisposed) {
      return false;
    }

    _errorMessage = null;
    notifyListeners();

    try {
      final disconnected = await _printerService.disconnect();

      if (_isDisposed) {
        return false;
      }

      if (!disconnected) {
        _errorMessage = 'Unable to disconnect from the printer.';
        notifyListeners();
      }

      return disconnected;
    } catch (error) {
      if (!_isDisposed) {
        _errorMessage = 'Printer disconnection failed: $error';
        notifyListeners();
      }

      return false;
    }
  }

  /// Clears the saved printer configuration for this POS device.
  Future<bool> clearConfiguration() async {
    if (_isDisposed) {
      return false;
    }

    _errorMessage = null;

    try {
      final configuration = _configuration;
      final connectedDevice = _printerService.connectedDevice;

      // Disconnect if the saved printer is currently connected.
      if (configuration != null &&
          connectedDevice?.address == configuration.printerAddress) {
        final disconnected = await _printerService.disconnect();

        if (!disconnected) {
          _errorMessage =
              'Disconnect the printer before clearing its configuration.';
          notifyListeners();
          return false;
        }
      }

      final deleted = await _configurationService.deleteConfiguration(
        _deviceId,
      );

      if (_isDisposed) {
        return false;
      }

      if (!deleted) {
        _errorMessage = 'No saved printer configuration was found.';
        notifyListeners();
        return false;
      }

      _configuration = null;
      notifyListeners();

      return true;
    } catch (error) {
      if (!_isDisposed) {
        _errorMessage = 'Unable to clear printer configuration: $error';
        notifyListeners();
      }

      return false;
    }
  }

  void _handleConnectionStateChanged(PrinterConnectionState state) {
    if (_isDisposed || _connectionState == state) {
      return;
    }

    _connectionState = state;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;

    final subscription = _connectionSubscription;
    _connectionSubscription = null;

    if (subscription != null) {
      unawaited(subscription.cancel());
    }

    super.dispose();
  }
}
