import 'dart:convert';

import 'package:crafting_mpos/features/activation/models/license_verification_result.dart';
import 'package:crafting_mpos/features/activation/services/license_verifier.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const keyId = 'cc-2026-01';

  final algorithm = Ed25519();

  late SimpleKeyPair keyPair;
  late List<int> publicKeyBytes;
  late LicenseVerifier verifier;

  setUp(() async {
    keyPair = await algorithm.newKeyPair();

    final publicKey = await keyPair.extractPublicKey();
    publicKeyBytes = publicKey.bytes;

    verifier = LicenseVerifier(trustedPublicKeys: {keyId: publicKeyBytes});
  });

  Map<String, dynamic> validPayload({
    int version = 1,
    String businessName = 'ABC Traders',
    String licenseId = 'license_12345678',
    int issuedAt = 1796040000,
    String plan = 'lifetime',
    int? maxDevices,
  }) {
    return {
      'v': version,
      'kid': keyId,
      'lid': licenseId,
      'bn': businessName,
      'iat': issuedAt,
      'plan': plan,
      'max_devices': maxDevices,
    };
  }

  String encodeBase64Url(List<int> bytes) {
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  Future<String> createSignedCode(
    Map<String, dynamic> payload, {
    List<int>? signatureOverride,
  }) async {
    final payloadBytes = utf8.encode(jsonEncode(payload));

    final signature =
        signatureOverride ??
        (await algorithm.sign(payloadBytes, keyPair: keyPair)).bytes;

    return 'CMP1.'
        '${encodeBase64Url(payloadBytes)}.'
        '${encodeBase64Url(signature)}';
  }

  group('LicenseVerifier', () {
    test('accepts a valid lifetime license with unlimited devices', () async {
      final code = await createSignedCode(validPayload());

      final result = await verifier.verify(code);

      expect(result.isValid, isTrue);
      expect(result.failure, isNull);
      expect(result.claims, isNotNull);
      expect(result.claims!.licenseId, 'license_12345678');
      expect(result.claims!.businessName, 'ABC Traders');
      expect(result.claims!.isLifetime, isTrue);
      expect(result.claims!.hasUnlimitedDevices, isTrue);
      expect(result.claims!.maxDevices, isNull);
    });

    test('accepts a valid license with a device limit', () async {
      final code = await createSignedCode(validPayload(maxDevices: 5));

      final result = await verifier.verify(code);

      expect(result.isValid, isTrue);
      expect(result.claims!.maxDevices, 5);
      expect(result.claims!.hasUnlimitedDevices, isFalse);
    });

    test('rejects a tampered business name', () async {
      final originalPayload = validPayload();

      final originalCode = await createSignedCode(originalPayload);
      final originalParts = originalCode.split('.');

      final tamperedPayload = validPayload(businessName: 'Different Business');

      final tamperedBytes = utf8.encode(jsonEncode(tamperedPayload));

      final tamperedCode =
          'CMP1.'
          '${encodeBase64Url(tamperedBytes)}.'
          '${originalParts[2]}';

      final result = await verifier.verify(tamperedCode);

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.invalidSignature);
    });

    test('rejects an invalid signature', () async {
      final code = await createSignedCode(
        validPayload(),
        signatureOverride: List<int>.filled(64, 0),
      );

      final result = await verifier.verify(code);

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.invalidSignature);
    });

    test('rejects an unknown signing key', () async {
      final code = await createSignedCode(validPayload());

      final unknownKeyVerifier = LicenseVerifier(trustedPublicKeys: const {});

      final result = await unknownKeyVerifier.verify(code);

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.unknownSigningKey);
    });

    test('rejects malformed activation codes', () async {
      final result = await verifier.verify('INVALID-CODE');

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.malformedCode);
    });

    test('rejects unsupported license versions', () async {
      final code = await createSignedCode(validPayload(version: 2));

      final result = await verifier.verify(code);

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.unsupportedVersion);
    });

    test('rejects invalid license identifiers', () async {
      final code = await createSignedCode(validPayload(licenseId: 'bad'));

      final result = await verifier.verify(code);

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.invalidPayload);
    });

    test('rejects invalid business names', () async {
      final code = await createSignedCode(validPayload(businessName: 'A'));

      final result = await verifier.verify(code);

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.invalidPayload);
    });

    test('rejects zero or negative device limits', () async {
      for (final limit in [0, -1]) {
        final code = await createSignedCode(validPayload(maxDevices: limit));

        final result = await verifier.verify(code);

        expect(result.isValid, isFalse);
        expect(result.failure, LicenseVerificationFailure.invalidPayload);
      }
    });

    test('rejects unsupported license plans', () async {
      final code = await createSignedCode(validPayload(plan: 'monthly'));

      final result = await verifier.verify(code);

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.invalidPayload);
    });

    test('rejects payload missing max_devices', () async {
      final payload = validPayload()..remove('max_devices');
      final code = await createSignedCode(payload);

      final result = await verifier.verify(code);

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.invalidPayload);
    });

    test('rejects payload containing unexpected fields', () async {
      final payload = validPayload()..['unexpected'] = 'unsupported';

      final code = await createSignedCode(payload);

      final result = await verifier.verify(code);

      expect(result.isValid, isFalse);
      expect(result.failure, LicenseVerificationFailure.invalidPayload);
    });
  });
}
