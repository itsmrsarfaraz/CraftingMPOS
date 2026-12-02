import 'package:flutter/foundation.dart';

import '../models/license_activation_result.dart';
import '../services/license_activation_service.dart';

class LicenseActivationController extends ChangeNotifier {
  LicenseActivationController({required this._activationService});

  final LicenseActivationService _activationService;

  bool _isActivating = false;
  bool _isDisposed = false;

  LicenseActivationResult? _result;
  String? _errorMessage;

  bool get isActivating => _isActivating;

  LicenseActivationResult? get result => _result;

  String? get errorMessage => _errorMessage;

  bool get isActivated => _result?.isSuccess ?? false;

  /// Submits the supplied business name and activation code.
  Future<LicenseActivationResult?> activate({
    required String businessName,
    required String activationCode,
  }) async {
    if (_isDisposed || _isActivating) {
      return null;
    }

    _isActivating = true;
    _result = null;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _activationService.activate(
        businessName: businessName,
        activationCode: activationCode,
      );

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

  /// Clears the previous result before another submission.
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
