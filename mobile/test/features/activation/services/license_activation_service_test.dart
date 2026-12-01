import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/core/database/app_database.dart'
    hide LicenseActivation;
import 'package:crafting_mpos/features/activation/models/license_activation_result.dart';
import 'package:crafting_mpos/features/activation/models/license_verification_result.dart';
import 'package:crafting_mpos/features/activation/repositories/drift_license_activation_repository.dart';
import 'package:crafting_mpos/features/activation/services/license_activation_service.dart';
import 'package:crafting_mpos/features/activation/services/license_verifier.dart';

void main() {
  const keyId = 'cc-2026-01';

  final algorithm = Ed25519();

  late AppDatabase database;
  late DriftLicenseActivationRepository repository;
  late LicenseVerifier verifier;
  late LicenseActivationService service;
  late SimpleKeyPair keyPair;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftLicenseActivationRepository(database);

    keyPair = await algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();

    verifier = LicenseVerifier(trustedPublicKeys: {keyId: publicKey.bytes});

    service = LicenseActivationService(
      verifier: verifier,
      repository: repository,
    );
  });

  tearDown(() async {
    await database.close();
  });

  Map<String, dynamic> validPayload({
    String businessName = 'ABC Traders',
    String licenseId = 'license_12345678',
    int maxDevices = 0,
  }) {
    return {
      'v': 1,
      'kid': keyId,
      'lid': licenseId,
      'bn': businessName,
      'iat': 1796040000,
      'plan': 'lifetime',
      'max_devices': maxDevices == 0 ? null : maxDevices,
    };
  }

  String encodeBase64Url(List<int> bytes) {
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  Future<String> createSignedCode(Map<String, dynamic> payload) async {
    final payloadBytes = utf8.encode(jsonEncode(payload));

    final signature = await algorithm.sign(payloadBytes, keyPair: keyPair);

    return 'CMP1.'
        '${encodeBase64Url(payloadBytes)}.'
        '${encodeBase64Url(signature.bytes)}';
  }

  group('LicenseActivationService', () {
    test('activates a valid lifetime license', () async {
      final code = await createSignedCode(validPayload());

      final result = await service.activate(
        activationCode: code,
        businessName: 'ABC Traders',
      );

      expect(result.isSuccess, isTrue);
      expect(result.status, LicenseActivationStatus.activated);
      expect(result.activation, isNotNull);
      expect(result.activation!.claims.licenseId, 'license_12345678');

      final stored = await repository.getActive();

      expect(stored, isNotNull);
      expect(stored!.signedLicenseCode, code);
    });

    test('matches business names without case or surrounding spaces', () async {
      final code = await createSignedCode(validPayload());

      final result = await service.activate(
        activationCode: code,
        businessName: '  abc traders  ',
      );

      expect(result.isSuccess, isTrue);
    });

    test('rejects a mismatched business name', () async {
      final code = await createSignedCode(validPayload());

      final result = await service.activate(
        activationCode: code,
        businessName: 'XYZ Stores',
      );

      expect(result.isSuccess, isFalse);
      expect(result.status, LicenseActivationStatus.businessNameMismatch);
      expect(await repository.getActive(), isNull);
    });

    test('rejects an invalid activation code', () async {
      final result = await service.activate(
        activationCode: 'INVALID-CODE',
        businessName: 'ABC Traders',
      );

      expect(result.isSuccess, isFalse);
      expect(result.status, LicenseActivationStatus.invalidCode);
      expect(
        result.verificationFailure,
        LicenseVerificationFailure.malformedCode,
      );
      expect(await repository.getActive(), isNull);
    });

    test('does not replace an existing activation', () async {
      final firstCode = await createSignedCode(validPayload());

      await service.activate(
        activationCode: firstCode,
        businessName: 'ABC Traders',
      );

      final secondCode = await createSignedCode(
        validPayload(businessName: 'XYZ Stores', licenseId: 'license_87654321'),
      );

      final result = await service.activate(
        activationCode: secondCode,
        businessName: 'XYZ Stores',
      );

      expect(result.isSuccess, isFalse);
      expect(result.status, LicenseActivationStatus.alreadyActivated);

      final stored = await repository.getActive();

      expect(stored!.claims.licenseId, 'license_12345678');
      expect(stored.signedLicenseCode, firstCode);
    });

    test('returns notActivated when no activation exists', () async {
      final result = await service.getActiveActivation();

      expect(result.isSuccess, isFalse);
      expect(result.status, LicenseActivationStatus.notActivated);
    });

    test('loads and reverifies a valid stored activation', () async {
      final code = await createSignedCode(validPayload());

      await service.activate(activationCode: code, businessName: 'ABC Traders');

      final result = await service.getActiveActivation();

      expect(result.isSuccess, isTrue);
      expect(result.activation, isNotNull);
      expect(result.activation!.claims.licenseId, 'license_12345678');
      expect(result.activation!.signedLicenseCode, code);
    });

    test('rejects stored claims that differ from the signed license', () async {
      final code = await createSignedCode(validPayload());

      await service.activate(activationCode: code, businessName: 'ABC Traders');

      await (database.update(
        database.licenseActivations,
      )..where((row) => row.id.equals('local_activation'))).write(
        const LicenseActivationsCompanion(
          businessName: Value('Tampered Business'),
        ),
      );

      final result = await service.getActiveActivation();

      expect(result.isSuccess, isFalse);
      expect(result.status, LicenseActivationStatus.storedLicenseInvalid);
    });

    test('rejects a tampered stored activation code', () async {
      final code = await createSignedCode(validPayload());

      await service.activate(activationCode: code, businessName: 'ABC Traders');

      await (database.update(
        database.licenseActivations,
      )..where((row) => row.id.equals('local_activation'))).write(
        const LicenseActivationsCompanion(
          signedLicenseCode: Value('INVALID-CODE'),
        ),
      );

      final result = await service.getActiveActivation();

      expect(result.isSuccess, isFalse);
      expect(result.status, LicenseActivationStatus.storedLicenseInvalid);
      expect(
        result.verificationFailure,
        LicenseVerificationFailure.malformedCode,
      );
    });
  });
}
