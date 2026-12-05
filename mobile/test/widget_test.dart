import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/app/app_bootstrap.dart';
import 'package:crafting_mpos/app/crafting_mpos_app.dart';
import 'package:crafting_mpos/core/database/app_database.dart'
    show AppDatabase, BusinessSettingsCompanion;
import 'package:crafting_mpos/features/activation/controllers/license_activation_controller.dart';
import 'package:crafting_mpos/features/activation/models/license_activation.dart';
import 'package:crafting_mpos/features/activation/models/license_activation_result.dart';
import 'package:crafting_mpos/features/activation/models/license_claims.dart';
import 'package:crafting_mpos/features/activation/services/license_activation_service.dart';

void main() {
  group('CraftingMposApp license gate', () {
    late AppDatabase database;
    late _FakeLicenseActivationService service;
    late LicenseActivationController controller;
    late AppBootstrap bootstrap;

    Future<void> pumpApp(
      WidgetTester tester, {
      required LicenseActivationResult initialResult,
    }) async {
      database = AppDatabase(NativeDatabase.memory());
      service = _FakeLicenseActivationService();

      controller = LicenseActivationController(activationService: service);

      bootstrap = AppBootstrap.forTesting(
        database: database,
        activationController: controller,
        initialActivationResult: initialResult,
      );

      await tester.pumpWidget(CraftingMposApp(bootstrap: bootstrap));
      await tester.pumpAndSettle();
    }

    tearDown(() async {
      // Dispose through the application root, not directly.
      // Each test pumps the application out before teardown.
    });

    testWidgets('shows activation screen when no license exists', (
      tester,
    ) async {
      await pumpApp(
        tester,
        initialResult: LicenseActivationResult.failed(
          LicenseActivationStatus.notActivated,
        ),
      );

      expect(find.text('Activate CraftingMPOS'), findsOneWidget);
      expect(find.text('Activate license'), findsOneWidget);
      expect(find.text('Welcome to CraftingMPOS'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('transitions to business setup after successful activation', (
      tester,
    ) async {
      await pumpApp(
        tester,
        initialResult: LicenseActivationResult.failed(
          LicenseActivationStatus.notActivated,
        ),
      );

      service.onActivate =
          ({required businessName, required activationCode}) async {
            return LicenseActivationResult.success(_createActivation());
          };

      await tester.enterText(find.byType(TextFormField).first, 'Test Store');

      await tester.enterText(find.byType(TextFormField).last, 'CMP1.test.code');

      await tester.tap(find.text('Activate license'));
      await tester.pumpAndSettle();

      expect(service.activationCalls, 1);
      expect(controller.result, isNotNull);
      expect(controller.result!.status, LicenseActivationStatus.activated);
      expect(controller.isActivated, isTrue);

      expect(find.text('Set up your business'), findsOneWidget);
      expect(find.text('Business information'), findsOneWidget);
      expect(find.text('Test Store'), findsOneWidget);
      expect(find.text('Welcome to CraftingMPOS'), findsNothing);
      expect(find.text('Activate CraftingMPOS'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('blocks dashboard when stored license is invalid', (
      tester,
    ) async {
      await pumpApp(
        tester,
        initialResult: LicenseActivationResult.failed(
          LicenseActivationStatus.storedLicenseInvalid,
        ),
      );

      expect(find.text('License Verification Failed'), findsOneWidget);
      expect(find.text('Welcome to CraftingMPOS'), findsNothing);
      expect(find.text('Activate CraftingMPOS'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  testWidgets('opens login when business is already configured', (
    WidgetTester tester,
  ) async {
    final database = AppDatabase(NativeDatabase.memory());

    final now = DateTime.now();

    await database
        .into(database.businessSettings)
        .insert(
          BusinessSettingsCompanion.insert(
            id: 'business-test',
            businessName: 'Test Store',
            createdAt: now,
            updatedAt: now,
          ),
        );

    final controller = LicenseActivationController(
      activationService: _FakeLicenseActivationService(),
    );

    final bootstrap = AppBootstrap.forTesting(
      database: database,
      activationController: controller,
      initialActivationResult: LicenseActivationResult.success(
        _createActivation(),
      ),
    );

    await tester.pumpWidget(CraftingMposApp(bootstrap: bootstrap));

    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Business Modules'), findsNothing);
    expect(find.text('Point of Sale'), findsNothing);
    expect(find.text('Set up your business'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('completes business setup and opens login', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final database = AppDatabase(NativeDatabase.memory());

    final controller = LicenseActivationController(
      activationService: _FakeLicenseActivationService(),
    );

    final bootstrap = AppBootstrap.forTesting(
      database: database,
      activationController: controller,
      initialActivationResult: LicenseActivationResult.success(
        _createActivation(),
      ),
    );

    await tester.pumpWidget(CraftingMposApp(bootstrap: bootstrap));
    await tester.pumpAndSettle();

    expect(find.text('Set up your business'), findsOneWidget);

    // Step 1: Business information.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Step 2: Branch information.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Branch name'),
      'Main Branch',
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Branch code'),
      'MAIN-01',
    );

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Step 3: Owner account.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Owner full name'),
      'Test Owner',
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'testowner',
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'SecurePassword123!',
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm password'),
      'SecurePassword123!',
    );

    await tester.tap(find.text('Complete setup'));
    await tester.pumpAndSettle();

    // Verify that business setup opens the login screen.
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Business Modules'), findsNothing);
    expect(find.text('Set up your business'), findsNothing);

    // Step 4: Owner login.
    await tester.enterText(find.byType(TextFormField).first, 'testowner');

    await tester.enterText(
      find.byType(TextFormField).last,
      'SecurePassword123!',
    );

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    // Step 5: Branch selection.
    expect(find.text('Select your branch'), findsOneWidget);
    expect(find.text('Main Branch'), findsOneWidget);
    expect(find.text('Continue to dashboard'), findsOneWidget);

    // The business has one branch, which is automatically selected.
    await tester.tap(find.text('Continue to dashboard'));
    await tester.pumpAndSettle();

    // Step 6: Authenticated dashboard.
    expect(find.text('Welcome to CraftingMPOS'), findsOneWidget);
    expect(find.text('Business Modules'), findsOneWidget);
    expect(find.text('Point of Sale'), findsOneWidget);
    expect(find.text('Select your branch'), findsNothing);

    // Verify that the business was persisted.
    final businesses = await database.getAllBusinessSettings();
    expect(businesses, hasLength(1));
    expect(businesses.first.businessName, 'Test Store');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

LicenseActivation _createActivation() {
  return LicenseActivation(
    claims: LicenseClaims(
      version: 1,
      keyId: 'test-key',
      licenseId: 'test-license-12345678',
      businessName: 'Test Store',
      issuedAt: DateTime.utc(2026, 1, 1),
      plan: LicensePlan.lifetime,
      maxDevices: null,
    ),
    signedLicenseCode: 'CMP1.test.code',
    activatedAt: DateTime.utc(2026, 1, 1),
  );
}

class _FakeLicenseActivationService implements LicenseActivationService {
  int activationCalls = 0;

  Future<LicenseActivationResult> Function({
    required String businessName,
    required String activationCode,
  })
  onActivate = ({required businessName, required activationCode}) async {
    return LicenseActivationResult.failed(LicenseActivationStatus.invalidCode);
  };

  @override
  Future<LicenseActivationResult> activate({
    required String businessName,
    required String activationCode,
  }) {
    activationCalls++;

    return onActivate(
      businessName: businessName,
      activationCode: activationCode,
    );
  }

  @override
  Future<LicenseActivationResult> getActiveActivation() async {
    return LicenseActivationResult.failed(LicenseActivationStatus.notActivated);
  }
}
