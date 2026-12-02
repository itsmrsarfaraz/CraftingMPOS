import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/app/theme/app_theme.dart';
import 'package:crafting_mpos/features/activation/controllers/license_activation_controller.dart';
import 'package:crafting_mpos/features/activation/models/license_activation.dart';
import 'package:crafting_mpos/features/activation/models/license_activation_result.dart';
import 'package:crafting_mpos/features/activation/models/license_claims.dart';
import 'package:crafting_mpos/features/activation/presentation/license_activation_screen.dart';
import 'package:crafting_mpos/features/activation/services/license_activation_service.dart';

void main() {
  group('LicenseActivationScreen', () {
    late _FakeLicenseActivationService service;
    late LicenseActivationController controller;

    setUp(() {
      service = _FakeLicenseActivationService();
      controller = LicenseActivationController(activationService: service);
    });

    tearDown(() {
      controller.dispose();
    });

    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: LicenseActivationScreen(controller: controller),
        ),
      );
    }

    testWidgets('displays activation form and license information', (
      tester,
    ) async {
      await pumpScreen(tester);

      expect(find.text('Activate CraftingMPOS'), findsOneWidget);
      expect(find.text('Business name'), findsOneWidget);
      expect(find.text('Activation code'), findsOneWidget);
      expect(find.text('Activate license'), findsOneWidget);
      expect(find.text('Lifetime license'), findsOneWidget);
      expect(find.text('Unlimited devices'), findsOneWidget);
      expect(find.text('Offline activation'), findsOneWidget);
    });

    testWidgets('shows validation errors for empty fields', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.text('Activate license'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter your business name.'), findsOneWidget);
      expect(find.text('Please enter your activation code.'), findsOneWidget);
      expect(service.activationCalls, 0);
    });

    testWidgets('shows validation error for a short business name', (
      tester,
    ) async {
      await pumpScreen(tester);

      await tester.enterText(find.byType(TextFormField).first, 'A');

      await tester.enterText(find.byType(TextFormField).last, 'CMP1.test.code');

      await tester.tap(find.text('Activate license'));
      await tester.pumpAndSettle();

      expect(
        find.text('Business name must contain at least 2 characters.'),
        findsOneWidget,
      );
      expect(service.activationCalls, 0);
    });

    testWidgets('submits valid details and displays success', (tester) async {
      service.onActivate = (_, _) async {
        return LicenseActivationResult.success(_createActivation());
      };

      await pumpScreen(tester);

      await tester.enterText(find.byType(TextFormField).first, 'Test Store');

      await tester.enterText(find.byType(TextFormField).last, 'CMP1.test.code');

      await tester.tap(find.text('Activate license'));
      await tester.pumpAndSettle();

      expect(service.activationCalls, 1);
      expect(service.lastBusinessName, 'Test Store');
      expect(service.lastActivationCode, 'CMP1.test.code');
      expect(
        find.text('Your license has been activated successfully.'),
        findsOneWidget,
      );
    });

    testWidgets('displays invalid activation code feedback', (tester) async {
      service.onActivate = (_, _) async {
        return LicenseActivationResult.failed(
          LicenseActivationStatus.invalidCode,
        );
      };

      await pumpScreen(tester);

      await tester.enterText(find.byType(TextFormField).first, 'Test Store');

      await tester.enterText(find.byType(TextFormField).last, 'INVALID');

      await tester.tap(find.text('Activate license'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'The activation code is invalid. Please check it and try again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows loading state while activation is pending', (
      tester,
    ) async {
      final completer = Completer<LicenseActivationResult>();

      service.onActivate = (_, _) => completer.future;

      await pumpScreen(tester);

      await tester.enterText(find.byType(TextFormField).first, 'Test Store');

      await tester.enterText(find.byType(TextFormField).last, 'CMP1.test.code');

      await tester.tap(find.text('Activate license'));
      await tester.pump();

      expect(find.text('Activating...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      completer.complete(LicenseActivationResult.success(_createActivation()));

      await tester.pumpAndSettle();

      expect(find.text('Activate license'), findsOneWidget);
      expect(
        find.text('Your license has been activated successfully.'),
        findsOneWidget,
      );
    });
  });
}

LicenseActivation _createActivation() {
  final claims = LicenseClaims(
    version: 1,
    keyId: 'test-key',
    licenseId: 'license-123456',
    businessName: 'Test Store',
    issuedAt: DateTime.utc(2026, 1, 1),
    plan: LicensePlan.lifetime,
    maxDevices: null,
  );

  return LicenseActivation(
    claims: claims,
    signedLicenseCode: 'CMP1.test.code',
    activatedAt: DateTime.utc(2026, 1, 1),
  );
}

class _FakeLicenseActivationService implements LicenseActivationService {
  int activationCalls = 0;

  String? lastBusinessName;
  String? lastActivationCode;

  Future<LicenseActivationResult> Function(
    String businessName,
    String activationCode,
  )
  onActivate = (_, _) async {
    return LicenseActivationResult.failed(LicenseActivationStatus.invalidCode);
  };

  @override
  Future<LicenseActivationResult> activate({
    required String activationCode,
    required String businessName,
  }) {
    activationCalls++;
    lastBusinessName = businessName;
    lastActivationCode = activationCode;

    return onActivate(businessName, activationCode);
  }

  @override
  Future<LicenseActivationResult> getActiveActivation() async {
    return LicenseActivationResult.failed(LicenseActivationStatus.notActivated);
  }
}
