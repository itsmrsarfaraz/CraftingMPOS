import 'package:flutter/foundation.dart';

import '../models/license_activation_result.dart';
import '../services/license_activation_service.dart';
import '../services/license_key_activation_service.dart';

class LicenseActivationController extends ChangeNotifier {
  LicenseActivationController({
    required this._activationService,
    this._keyActivationService,
  });

  final LicenseActivationService _activationService;
  final LicenseKeyActivationService? _keyActivationService;

  bool _isActivating = false;
  bool _isDisposed = false;

  LicenseActivationResult? _result;
  String? _errorMessage;

  bool get isActivating => _isActivating;

  LicenseActivationResult? get result => _result;

  String? get errorMessage => _errorMessage;

  bool get isActivated => _result?.isSuccess ?? false;

  /// Activates an existing legacy CMP1 license.
  Future<LicenseActivationResult?> activate({
    required String businessName,
    required String activationCode,
  }) {
    return _runActivation(
      () => _activationService.activate(
        businessName: businessName,
        activationCode: activationCode,
      ),
    );
  }

  /// Activates a new license using its package and short activation key.
  Future<LicenseActivationResult?> activateWithKey({
    required String businessName,
    required String packageJson,
    required String activationKey,
  }) {
    final keyService = _keyActivationService;

    if (keyService == null) {
      return Future.value(null);
    }

    return _runActivation(
      () => keyService.activate(
        businessName: businessName,
        packageJson: packageJson,
        activationKey: activationKey,
      ),
    );
  }

  Future<LicenseActivationResult?> _runActivation(
    Future<LicenseActivationResult> Function() operation,
  ) async {
    if (_isDisposed || _isActivating) {
      return null;
    }

    _isActivating = true;
    _result = null;
    _errorMessage = null;

    notifyListeners();

    try {
      final result = await operation();

      if (_isDisposed) {
        return null;
      }

      _result = result;
      return result;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Activation could not be completed. Please try again.';
      }

      return null;
    } finally {
      _isActivating = false;

      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  void reset() {
    if (_isDisposed || _isActivating) {
      return;
    }

    _result = null;
    _errorMessage = null;

    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
