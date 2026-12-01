import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../models/license_claims.dart';
import '../models/license_verification_result.dart';

class LicenseVerifier {
  LicenseVerifier({required Map<String, List<int>> trustedPublicKeys})
    : _trustedPublicKeys = Map.unmodifiable(
        trustedPublicKeys.map(
          (key, value) => MapEntry(key, List<int>.unmodifiable(value)),
        ),
      ) {
    for (final entry in _trustedPublicKeys.entries) {
      if (entry.key.trim().isEmpty || entry.value.length != 32) {
        throw ArgumentError(
          'Each Ed25519 public key must have a non-empty ID '
          'and exactly 32 bytes.',
        );
      }
    }
  }

  final Map<String, List<int>> _trustedPublicKeys;

  final Ed25519 _algorithm = Ed25519();

  static const int _maximumCodeLength = 4096;
  static const int _maximumPayloadLength = 2048;

  Future<LicenseVerificationResult> verify(String activationCode) async {
    try {
      final code = activationCode.trim();

      if (code.isEmpty || code.length > _maximumCodeLength) {
        return _failed(LicenseVerificationFailure.malformedCode);
      }

      final parts = code.split('.');

      if (parts.length != 3 || parts[0] != 'CMP1') {
        return _failed(LicenseVerificationFailure.malformedCode);
      }

      final payloadBytes = _decodeBase64Url(parts[1]);
      final signatureBytes = _decodeBase64Url(parts[2]);

      if (payloadBytes == null ||
          payloadBytes.isEmpty ||
          payloadBytes.length > _maximumPayloadLength ||
          signatureBytes == null ||
          signatureBytes.length != 64) {
        return _failed(LicenseVerificationFailure.malformedCode);
      }

      final decodedPayload = jsonDecode(utf8.decode(payloadBytes));

      if (decodedPayload is! Map<String, dynamic>) {
        return _failed(LicenseVerificationFailure.invalidPayload);
      }

      // Read only the key identifier before verification.
      final keyId = decodedPayload['kid'];

      if (keyId is! String || keyId.trim().isEmpty) {
        return _failed(LicenseVerificationFailure.invalidPayload);
      }

      final publicKeyBytes = _trustedPublicKeys[keyId];

      if (publicKeyBytes == null) {
        return _failed(LicenseVerificationFailure.unknownSigningKey);
      }

      final publicKey = SimplePublicKey(
        publicKeyBytes,
        type: KeyPairType.ed25519,
      );

      final signature = Signature(signatureBytes, publicKey: publicKey);

      final signatureIsValid = await _algorithm.verify(
        payloadBytes,
        signature: signature,
      );

      if (!signatureIsValid) {
        return _failed(LicenseVerificationFailure.invalidSignature);
      }

      return _validateClaims(decodedPayload);
    } on FormatException {
      return _failed(LicenseVerificationFailure.malformedCode);
    } catch (_) {
      return _failed(LicenseVerificationFailure.invalidPayload);
    }
  }

  LicenseVerificationResult _validateClaims(Map<String, dynamic> payload) {
    try {
      const expectedKeys = {
        'v',
        'kid',
        'lid',
        'bn',
        'iat',
        'plan',
        'max_devices',
      };

      if (payload.length != expectedKeys.length ||
          !payload.keys.toSet().containsAll(expectedKeys)) {
        return _failed(LicenseVerificationFailure.invalidPayload);
      }

      final version = payload['v'];
      final keyId = payload['kid'];
      final licenseId = payload['lid'];
      final businessName = payload['bn'];
      final issuedAt = payload['iat'];
      final plan = payload['plan'];
      final maxDevices = payload['max_devices'];

      if (version != 1) {
        return _failed(LicenseVerificationFailure.unsupportedVersion);
      }

      if (keyId is! String ||
          licenseId is! String ||
          businessName is! String ||
          issuedAt is! int ||
          plan is! String) {
        return _failed(LicenseVerificationFailure.invalidPayload);
      }

      final normalizedBusinessName = businessName.trim();

      if (!RegExp(r'^[a-zA-Z0-9_-]{1,40}$').hasMatch(keyId) ||
          !RegExp(r'^[a-zA-Z0-9_-]{8,80}$').hasMatch(licenseId) ||
          normalizedBusinessName.length < 2 ||
          normalizedBusinessName.length > 150 ||
          issuedAt <= 0 ||
          plan != 'lifetime') {
        return _failed(LicenseVerificationFailure.invalidPayload);
      }

      if (maxDevices != null && (maxDevices is! int || maxDevices <= 0)) {
        return _failed(LicenseVerificationFailure.invalidPayload);
      }

      return LicenseVerificationResult.success(
        LicenseClaims(
          version: version,
          keyId: keyId,
          licenseId: licenseId,
          businessName: normalizedBusinessName,
          issuedAt: DateTime.fromMillisecondsSinceEpoch(
            issuedAt * 1000,
            isUtc: true,
          ),
          plan: LicensePlan.lifetime,
          maxDevices: maxDevices as int?,
        ),
      );
    } catch (_) {
      return _failed(LicenseVerificationFailure.invalidPayload);
    }
  }

  List<int>? _decodeBase64Url(String value) {
    if (value.isEmpty || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value)) {
      return null;
    }

    try {
      final decoded = base64Url.decode(base64Url.normalize(value));

      final canonical = base64Url.encode(decoded).replaceAll('=', '');

      if (canonical != value) {
        return null;
      }

      return decoded;
    } on FormatException {
      return null;
    }
  }

  LicenseVerificationResult _failed(LicenseVerificationFailure failure) {
    return LicenseVerificationResult.failed(failure);
  }
}
