import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/app/application_session_controller.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';
import 'package:crafting_mpos/features/authentication/models/authentication_result.dart';
import 'package:crafting_mpos/features/authentication/services/authentication_service.dart';
import 'package:crafting_mpos/features/authorization/services/authorization_service.dart';
import 'package:crafting_mpos/features/dashboard/presentation/dashboard_screen.dart';
import 'package:crafting_mpos/features/session_management/models/authenticated_session.dart';
import 'package:crafting_mpos/features/session_management/services/session_service.dart';

void main() {
  late FakeSessionService sessionService;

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

  const session = AuthenticatedSession(user: user, activeBranch: branch);

  Future<ApplicationSessionController> createController({
    Set<String> permissions = const {
      'sales.create',
      'products.view',
      'inventory.view',
      'customers.view',
      'purchases.view',
      'reports.view',
    },
  }) async {
    sessionService = FakeSessionService()..restoredSession = session;

    final controller = ApplicationSessionController(
      authenticationService: FakeAuthenticationService(),
      sessionService: sessionService,
      authorizationService: FakeAuthorizationService(permissions: permissions),
    );

    await controller.restoreSession();
    addTearDown(controller.dispose);

    return controller;
  }

  group('DashboardScreen', () {
    const screenWidths = [320.0, 360.0, 393.0, 600.0, 840.0, 1024.0];

    for (final width in screenWidths) {
      testWidgets('renders without overflow at ${width.toInt()} px', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1.0;

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = await createController();

        await tester.pumpWidget(
          MaterialApp(home: DashboardScreen(controller: controller)),
        );

        await tester.pumpAndSettle();

        expect(find.text('Welcome, Store Owner'), findsOneWidget);
        expect(find.text('Business Modules'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('displays authenticated user and active branch', (
      tester,
    ) async {
      final controller = await createController();

      await tester.pumpWidget(
        MaterialApp(home: DashboardScreen(controller: controller)),
      );

      expect(find.text('Welcome, Store Owner'), findsOneWidget);
      expect(find.text('Main Branch'), findsOneWidget);
      expect(find.text('Branch code: MAIN'), findsOneWidget);
    });

    testWidgets('displays all six modules when all permissions are granted', (
      tester,
    ) async {
      final controller = await createController();

      await tester.pumpWidget(
        MaterialApp(home: DashboardScreen(controller: controller)),
      );

      expect(find.text('Point of Sale'), findsOneWidget);
      expect(find.text('Products'), findsOneWidget);
      expect(find.text('Inventory'), findsOneWidget);
      expect(find.text('Customers'), findsOneWidget);
      expect(find.text('Purchases'), findsOneWidget);
      expect(find.text('Reports'), findsOneWidget);
    });

    testWidgets('hides modules without the required permissions', (
      tester,
    ) async {
      final controller = await createController(
        permissions: {'products.view', 'customers.view'},
      );

      await tester.pumpWidget(
        MaterialApp(home: DashboardScreen(controller: controller)),
      );

      expect(find.text('Products'), findsOneWidget);
      expect(find.text('Customers'), findsOneWidget);

      expect(find.text('Point of Sale'), findsNothing);
      expect(find.text('Inventory'), findsNothing);
      expect(find.text('Purchases'), findsNothing);
      expect(find.text('Reports'), findsNothing);
    });

    testWidgets('shows an empty state when no module permissions exist', (
      tester,
    ) async {
      final controller = await createController(permissions: {});

      await tester.pumpWidget(
        MaterialApp(home: DashboardScreen(controller: controller)),
      );

      expect(find.text('No modules available'), findsOneWidget);
      expect(find.text('Products'), findsNothing);
      expect(find.text('Point of Sale'), findsNothing);
    });

    testWidgets('logs out after confirmation', (tester) async {
      final controller = await createController();

      await tester.pumpWidget(
        MaterialApp(home: DashboardScreen(controller: controller)),
      );

      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();

      expect(
        find.text('Are you sure you want to sign out of CraftingMPOS?'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();

      expect(sessionService.logoutCallCount, 1);
      expect(controller.status, ApplicationSessionStatus.unauthenticated);
      expect(controller.session, isNull);
      expect(controller.permissions, isEmpty);
    });

    testWidgets('handles increased system font size on narrow screens', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = await createController();

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 900),
              textScaler: TextScaler.linear(1.5),
            ),
            child: DashboardScreen(controller: controller),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Welcome, Store Owner'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('opens Products when the Products module is tapped', (
      tester,
    ) async {
      final controller = await createController();
      var productsOpened = false;

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            controller: controller,
            onOpenProducts: () {
              productsOpened = true;
            },
          ),
        ),
      );

      final productsFinder = find.text('Products');

      await tester.ensureVisible(productsFinder);
      await tester.pumpAndSettle();
      await tester.tap(productsFinder);
      await tester.pumpAndSettle();

      expect(productsOpened, isTrue);
    });
  });
}

class FakeAuthenticationService implements AuthenticationService {
  @override
  Future<AuthenticationResult> authenticate({
    required String username,
    required String password,
  }) async {
    return const AuthenticationResult.failed(
      AuthenticationFailure.invalidCredentials,
    );
  }
}

class FakeSessionService implements SessionService {
  AuthenticatedSession? restoredSession;
  int logoutCallCount = 0;

  @override
  Future<AuthenticatedSession> createSession(AuthenticatedUser user) async {
    return AuthenticatedSession(user: user, activeBranch: null);
  }

  @override
  Future<AuthenticatedSession?> restoreSession() async {
    return restoredSession;
  }

  @override
  Future<AuthenticatedSession> selectBranch(String branchId) async {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() async {
    logoutCallCount++;
  }
}

class FakeAuthorizationService implements AuthorizationService {
  FakeAuthorizationService({required this.permissions});

  final Set<String> permissions;

  @override
  Future<Set<String>> getPermissions(AuthenticatedSession session) async {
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
