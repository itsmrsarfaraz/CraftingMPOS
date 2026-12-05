import 'package:flutter_test/flutter_test.dart';
import 'package:crafting_mpos/app/application_session_controller.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';
import 'package:crafting_mpos/features/authentication/models/authentication_result.dart';
import 'package:crafting_mpos/features/authentication/services/authentication_service.dart';
import 'package:crafting_mpos/features/authorization/services/authorization_service.dart';
import 'package:crafting_mpos/features/session_management/models/authenticated_session.dart';
import 'package:crafting_mpos/features/session_management/services/session_service.dart';

void main() {
  late FakeAuthenticationService authenticationService;
  late FakeSessionService sessionService;
  late FakeAuthorizationService authorizationService;
  late ApplicationSessionController controller;

  const branch = AuthenticatedBranch(
    id: 'branch-1',
    name: 'Main Branch',
    code: 'MAIN',
  );

  const user = AuthenticatedUser(
    id: 'user-1',
    businessId: 'business-1',
    username: 'owner',
    displayName: 'Store Owner',
    branches: [branch],
  );

  const branchlessSession = AuthenticatedSession(
    user: user,
    activeBranch: null,
  );

  const authenticatedSession = AuthenticatedSession(
    user: user,
    activeBranch: branch,
  );

  setUp(() {
    authenticationService = FakeAuthenticationService();
    sessionService = FakeSessionService();
    authorizationService = FakeAuthorizationService();

    controller = ApplicationSessionController(
      authenticationService: authenticationService,
      sessionService: sessionService,
      authorizationService: authorizationService,
    );
  });

  tearDown(() {
    controller.dispose();
  });

  group('ApplicationSessionController', () {
    test('starts in the initial state without permissions', () {
      expect(controller.status, ApplicationSessionStatus.initial);
      expect(controller.session, isNull);
      expect(controller.permissions, isEmpty);
      expect(controller.isBusy, isFalse);
      expect(controller.hasPermission('products.view'), isFalse);
    });

    test('restores no session as unauthenticated', () async {
      await controller.restoreSession();

      expect(controller.status, ApplicationSessionStatus.unauthenticated);
      expect(controller.session, isNull);
      expect(controller.permissions, isEmpty);
    });

    test('restores a session without a branch into branch selection', () async {
      sessionService.restoredSession = branchlessSession;

      await controller.restoreSession();

      expect(controller.status, ApplicationSessionStatus.branchSelection);
      expect(controller.session, same(branchlessSession));
      expect(controller.permissions, isEmpty);
      expect(authorizationService.getPermissionsCallCount, 0);
    });

    test('restores a selected branch and loads permissions', () async {
      sessionService.restoredSession = authenticatedSession;
      authorizationService.permissions = {'products.view', 'sales.create'};

      await controller.restoreSession();

      expect(controller.status, ApplicationSessionStatus.authenticated);
      expect(controller.session, same(authenticatedSession));
      expect(controller.hasPermission('products.view'), isTrue);
      expect(controller.hasPermission('sales.create'), isTrue);
      expect(controller.hasPermission('users.manage'), isFalse);
    });

    test('handles failed authentication without creating a session', () async {
      authenticationService.result = const AuthenticationResult.failed(
        AuthenticationFailure.invalidCredentials,
      );

      await controller.authenticate(
        username: 'owner',
        password: 'wrong-password',
      );

      expect(controller.status, ApplicationSessionStatus.unauthenticated);
      expect(
        controller.authenticationFailure,
        AuthenticationFailure.invalidCredentials,
      );
      expect(controller.session, isNull);
      expect(sessionService.createSessionCallCount, 0);
    });

    test('successful authentication creates a branchless session', () async {
      authenticationService.result = const AuthenticationResult.success(user);
      sessionService.createdSession = branchlessSession;

      await controller.authenticate(
        username: 'owner',
        password: 'correct-password',
      );

      expect(controller.status, ApplicationSessionStatus.branchSelection);
      expect(controller.session, same(branchlessSession));
      expect(controller.permissions, isEmpty);
      expect(sessionService.createSessionCallCount, 1);
      expect(authorizationService.getPermissionsCallCount, 0);
    });

    test(
      'branch selection loads permissions and authenticates the user',
      () async {
        controller
          ..addListener(() {})
          ..removeListener(() {});

        authenticationService.result = const AuthenticationResult.success(user);
        sessionService.createdSession = branchlessSession;
        sessionService.selectedSession = authenticatedSession;
        authorizationService.permissions = {'products.view'};

        await controller.authenticate(
          username: 'owner',
          password: 'correct-password',
        );

        await controller.selectBranch(branch.id);

        expect(controller.status, ApplicationSessionStatus.authenticated);
        expect(controller.session, same(authenticatedSession));
        expect(controller.hasPermission('products.view'), isTrue);
        expect(sessionService.selectedBranchId, branch.id);
      },
    );

    test('logout clears the session and permissions', () async {
      sessionService.restoredSession = authenticatedSession;
      authorizationService.permissions = {'products.view'};

      await controller.restoreSession();
      expect(controller.hasPermission('products.view'), isTrue);

      await controller.logout();

      expect(controller.status, ApplicationSessionStatus.unauthenticated);
      expect(controller.session, isNull);
      expect(controller.permissions, isEmpty);
      expect(controller.hasPermission('products.view'), isFalse);
      expect(sessionService.logoutCallCount, 1);
    });

    test('fails closed when session restoration throws', () async {
      sessionService.restoreError = Exception('Database unavailable');

      await controller.restoreSession();

      expect(controller.status, ApplicationSessionStatus.error);
      expect(controller.session, isNull);
      expect(controller.permissions, isEmpty);
      expect(controller.errorMessage, contains('Database unavailable'));
    });

    test('fails closed when permission loading throws', () async {
      sessionService.restoredSession = authenticatedSession;
      authorizationService.getPermissionsError = Exception(
        'Authorization unavailable',
      );

      await controller.restoreSession();

      expect(controller.status, ApplicationSessionStatus.error);
      expect(controller.session, isNull);
      expect(controller.permissions, isEmpty);
      expect(controller.hasPermission('products.view'), isFalse);
    });

    test('does not grant permissions before branch selection', () async {
      authenticationService.result = const AuthenticationResult.success(user);
      sessionService.createdSession = branchlessSession;

      await controller.authenticate(
        username: 'owner',
        password: 'correct-password',
      );

      expect(controller.hasPermission('products.view'), isFalse);
      expect(controller.permissions, isEmpty);
    });

    test('clears busy state after authentication completes', () async {
      authenticationService.result = const AuthenticationResult.failed(
        AuthenticationFailure.invalidCredentials,
      );

      await controller.authenticate(
        username: 'owner',
        password: 'wrong-password',
      );

      expect(controller.isBusy, isFalse);
    });

    test(
      'failed reauthentication clears previous session and permissions',
      () async {
        sessionService.restoredSession = authenticatedSession;
        authorizationService.permissions = {'products.view'};

        await controller.restoreSession();

        expect(controller.hasPermission('products.view'), isTrue);

        authenticationService.result = const AuthenticationResult.failed(
          AuthenticationFailure.invalidCredentials,
        );

        await controller.authenticate(
          username: 'owner',
          password: 'wrong-password',
        );

        expect(controller.status, ApplicationSessionStatus.unauthenticated);
        expect(controller.session, isNull);
        expect(controller.permissions, isEmpty);
        expect(controller.hasPermission('products.view'), isFalse);
        expect(
          controller.authenticationFailure,
          AuthenticationFailure.invalidCredentials,
        );
      },
    );
  });
}

class FakeAuthenticationService implements AuthenticationService {
  AuthenticationResult result = const AuthenticationResult.failed(
    AuthenticationFailure.invalidCredentials,
  );

  @override
  Future<AuthenticationResult> authenticate({
    required String username,
    required String password,
  }) async {
    return result;
  }
}

class FakeSessionService implements SessionService {
  AuthenticatedSession? restoredSession;
  AuthenticatedSession? createdSession;
  AuthenticatedSession? selectedSession;

  Object? restoreError;
  Object? selectBranchError;

  String? selectedBranchId;

  int createSessionCallCount = 0;
  int logoutCallCount = 0;

  @override
  Future<AuthenticatedSession> createSession(AuthenticatedUser user) async {
    createSessionCallCount++;

    return createdSession ??
        AuthenticatedSession(user: user, activeBranch: null);
  }

  @override
  Future<AuthenticatedSession?> restoreSession() async {
    if (restoreError != null) throw restoreError!;
    return restoredSession;
  }

  @override
  Future<AuthenticatedSession> selectBranch(String branchId) async {
    if (selectBranchError != null) throw selectBranchError!;

    selectedBranchId = branchId;

    return selectedSession ??
        AuthenticatedSession(user: createdSession!.user, activeBranch: null);
  }

  @override
  Future<void> logout() async {
    logoutCallCount++;
  }
}

class FakeAuthorizationService implements AuthorizationService {
  Set<String> permissions = {};
  Object? getPermissionsError;
  int getPermissionsCallCount = 0;

  @override
  Future<Set<String>> getPermissions(AuthenticatedSession session) async {
    getPermissionsCallCount++;

    if (getPermissionsError != null) throw getPermissionsError!;

    return permissions;
  }

  @override
  Future<bool> hasPermission(
    AuthenticatedSession session,
    String permissionSlug,
  ) async {
    return permissions.contains(permissionSlug);
  }
}
