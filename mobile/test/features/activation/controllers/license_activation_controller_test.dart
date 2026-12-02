import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/features/activation/controllers/license_activation_controller.dart';
import 'package:crafting_mpos/features/activation/models/license_activation.dart';
import 'package:crafting_mpos/features/activation/models/license_activation_result.dart';
import 'package:crafting_mpos/features/activation/models/license_claims.dart';
import 'package:crafting_mpos/features/activation/services/license_activation_service.dart';

void main() {
  group('LicenseActivationController', () {
    late bool controllerDisposed;
    late _FakeLicenseActivationService service;
    late LicenseActivationController controller;

    setUp(() {
      service = _FakeLicenseActivationService();
      controllerDisposed = false;

      controller = LicenseActivationController(activationService: service);
    });

    tearDown(() {
      if (!controllerDisposed) {
        controller.dispose();
      }
    });

    test('activates successfully and exposes the result', () async {
      final activation = _createActivation();

      service.onActivate = (_, _) async {
        return LicenseActivationResult.success(activation);
      };

      final result = await controller.activate(
        businessName: 'Test Store',
        activationCode: 'CMP1.test.code',
      );

      expect(result?.isSuccess, isTrue);
      expect(controller.result, same(result));
      expect(controller.result?.activation, same(activation));
      expect(controller.isActivated, isTrue);
      expect(controller.isActivating, isFalse);
      expect(controller.errorMessage, isNull);
    });

    test('exposes an unsuccessful activation result', () async {
      service.onActivate = (_, _) async {
        return LicenseActivationResult.failed(
          LicenseActivationStatus.invalidCode,
        );
      };

      final result = await controller.activate(
        businessName: 'Test Store',
        activationCode: 'INVALID',
      );

      expect(result?.status, LicenseActivationStatus.invalidCode);
      expect(controller.result?.status, LicenseActivationStatus.invalidCode);
      expect(controller.isActivated, isFalse);
      expect(controller.errorMessage, isNull);
    });

    test('prevents duplicate submissions while activating', () async {
      final completer = Completer<LicenseActivationResult>();
      var activationCalls = 0;

      service.onActivate = (_, _) {
        activationCalls++;
        return completer.future;
      };

      final firstRequest = controller.activate(
        businessName: 'Test Store',
        activationCode: 'CMP1.test.code',
      );

      expect(controller.isActivating, isTrue);

      final secondResult = await controller.activate(
        businessName: 'Test Store',
        activationCode: 'CMP1.test.code',
      );

      expect(secondResult, isNull);
      expect(activationCalls, 1);

      completer.complete(LicenseActivationResult.success(_createActivation()));

      final firstResult = await firstRequest;

      expect(firstResult?.isSuccess, isTrue);
      expect(controller.isActivating, isFalse);
      expect(activationCalls, 1);
    });

    test(
      'handles service exceptions without exposing internal details',
      () async {
        service.onActivate = (_, _) async {
          throw Exception('Internal database error');
        };

        final result = await controller.activate(
          businessName: 'Test Store',
          activationCode: 'CMP1.test.code',
        );

        expect(result, isNull);
        expect(controller.result, isNull);
        expect(controller.errorMessage, isNotNull);
        expect(
          controller.errorMessage,
          'Activation could not be completed. Please try again.',
        );
        expect(controller.isActivating, isFalse);
      },
    );

    test('reset clears the previous result and error', () async {
      service.onActivate = (_, _) async {
        return LicenseActivationResult.failed(
          LicenseActivationStatus.invalidCode,
        );
      };

      await controller.activate(
        businessName: 'Test Store',
        activationCode: 'INVALID',
      );

      expect(controller.result, isNotNull);

      controller.reset();

      expect(controller.result, isNull);
      expect(controller.errorMessage, isNull);
      expect(controller.isActivated, isFalse);
    });

    test('reset does nothing while activation is in progress', () async {
      final completer = Completer<LicenseActivationResult>();

      service.onActivate = (_, _) => completer.future;

      final request = controller.activate(
        businessName: 'Test Store',
        activationCode: 'CMP1.test.code',
      );

      controller.reset();

      expect(controller.isActivating, isTrue);

      completer.complete(LicenseActivationResult.success(_createActivation()));

      await request;
    });

    test('does not update state after disposal during activation', () async {
      final completer = Completer<LicenseActivationResult>();
      var notifications = 0;

      service.onActivate = (_, _) => completer.future;

      controller.addListener(() {
        notifications++;
      });

      final request = controller.activate(
        businessName: 'Test Store',
        activationCode: 'CMP1.test.code',
      );

      expect(notifications, 1);

      controller.dispose();
      controllerDisposed = true;

      completer.complete(LicenseActivationResult.success(_createActivation()));

      final result = await request;

      expect(result, isNull);
      expect(notifications, 1);
    });

    test('does not start activation after disposal', () async {
      controller.dispose();
      controllerDisposed = true;

      final result = await controller.activate(
        businessName: 'Test Store',
        activationCode: 'CMP1.test.code',
      );

      expect(result, isNull);
      expect(controller.isActivating, isFalse);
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
    return onActivate(businessName, activationCode);
  }

  @override
  Future<LicenseActivationResult> getActiveActivation() async {
    return LicenseActivationResult.failed(LicenseActivationStatus.notActivated);
  }
}
