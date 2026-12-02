import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/app/app_bootstrap.dart';
import 'package:crafting_mpos/app/crafting_mpos_app.dart';
import 'package:crafting_mpos/core/database/app_database.dart' show AppDatabase;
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

    testWidgets('transitions to dashboard after successful activation', (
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

      expect(find.text('Welcome to CraftingMPOS'), findsOneWidget);
      expect(find.text('Business Modules'), findsOneWidget);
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

  testWidgets('CraftingMPOS dashboard loads with a valid license', (
    WidgetTester tester,
  ) async {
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

    expect(find.text('CraftingMPOS'), findsOneWidget);
    expect(find.text('Welcome to CraftingMPOS'), findsOneWidget);
    expect(find.text('Business Modules'), findsOneWidget);
    expect(find.text('Point of Sale'), findsOneWidget);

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
