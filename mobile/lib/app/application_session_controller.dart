import 'package:flutter/foundation.dart';

import '../features/authentication/models/authentication_result.dart';
import '../features/authentication/services/authentication_service.dart';
import '../features/authorization/services/authorization_service.dart';
import '../features/session_management/models/authenticated_session.dart';
import '../features/session_management/services/session_service.dart';

enum ApplicationSessionStatus {
  initial,
  restoring,
  unauthenticated,
  branchSelection,
  authenticated,
  error,
}

class ApplicationSessionController extends ChangeNotifier {
  ApplicationSessionController({
    required this._authenticationService,
    required this._sessionService,
    required this._authorizationService,
  });

  final AuthenticationService _authenticationService;
  final SessionService _sessionService;
  final AuthorizationService _authorizationService;

  ApplicationSessionStatus _status = ApplicationSessionStatus.initial;
  AuthenticatedSession? _session;
  Set<String> _permissions = const {};
  AuthenticationFailure? _authenticationFailure;
  String? _errorMessage;
  bool _isBusy = false;

  ApplicationSessionStatus get status => _status;
  AuthenticatedSession? get session => _session;
  Set<String> get permissions => _permissions;
  AuthenticationFailure? get authenticationFailure => _authenticationFailure;
  String? get errorMessage => _errorMessage;
  bool get isBusy => _isBusy;

  bool hasPermission(String permissionSlug) {
    return _status == ApplicationSessionStatus.authenticated &&
        _permissions.contains(permissionSlug);
  }

  Future<void> restoreSession() async {
    if (_isBusy) return;

    _setBusy(true);
    _status = ApplicationSessionStatus.restoring;
    _clearAuthentication();
    _errorMessage = null;
    notifyListeners();

    try {
      final restoredSession = await _sessionService.restoreSession();

      if (restoredSession == null) {
        _status = ApplicationSessionStatus.unauthenticated;
      } else {
        await _applySession(restoredSession);
      }
    } catch (error) {
      _clearAuthentication();
      _status = ApplicationSessionStatus.error;
      _errorMessage = error.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> authenticate({
    required String username,
    required String password,
  }) async {
    if (_isBusy) return;

    _setBusy(true);

    // Revoke any previous in-memory authentication before retrying.
    _clearAuthentication();
    _status = ApplicationSessionStatus.unauthenticated;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _authenticationService.authenticate(
        username: username,
        password: password,
      );

      if (!result.isSuccess) {
        _authenticationFailure = result.failure;
        return;
      }

      final authenticatedUser = result.user!;

      _session = await _sessionService.createSession(authenticatedUser);
      _permissions = const {};
      _status = ApplicationSessionStatus.branchSelection;
    } catch (error) {
      _clearAuthentication();
      _status = ApplicationSessionStatus.error;
      _errorMessage = error.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> selectBranch(String branchId) async {
    if (_isBusy || _session == null) return;

    _setBusy(true);
    _errorMessage = null;
    notifyListeners();

    try {
      final selectedSession = await _sessionService.selectBranch(branchId);
      await _applySession(selectedSession);
    } catch (error) {
      _permissions = const {};
      _status = ApplicationSessionStatus.error;
      _errorMessage = error.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> logout() async {
    if (_isBusy) return;

    _setBusy(true);

    // Revoke in-memory access immediately.
    _clearAuthentication();
    _status = ApplicationSessionStatus.unauthenticated;
    _errorMessage = null;
    notifyListeners();

    try {
      await _sessionService.logout();
    } catch (error) {
      _status = ApplicationSessionStatus.error;
      _errorMessage = error.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> _applySession(AuthenticatedSession session) async {
    _session = session;

    if (!session.hasSelectedBranch) {
      _permissions = const {};
      _status = ApplicationSessionStatus.branchSelection;
      return;
    }

    final permissions = await _authorizationService.getPermissions(session);

    _permissions = Set.unmodifiable(permissions);
    _status = ApplicationSessionStatus.authenticated;
  }

  void _clearAuthentication() {
    _session = null;
    _permissions = const {};
    _authenticationFailure = null;
  }

  void _setBusy(bool value) {
    _isBusy = value;
    notifyListeners();
  }
}
