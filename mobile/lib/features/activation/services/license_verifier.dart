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

  static const String _packageFormat = 'CraftingMPOS-License';
  static const int _packageVersion = 1;

  static final RegExp _activationKeyPattern = RegExp(
    r'^[A-Z0-9]{4}(?:-[A-Z0-9]{4}){3}$',
  );

  /// Accepts either a legacy CMP1 code or a new license package.
  Future<LicenseVerificationResult> verify(String activationCode) async {
    try {
      final input = activationCode.trim();

      if (input.isEmpty || input.length > _maximumCodeLength) {
        return _failed(LicenseVerificationFailure.malformedCode);
      }

      if (input.startsWith('CMP1.')) {
        return await _verifySignedCode(input);
      }

      return await _verifyPackage(input);
    } on FormatException {
      return _failed(LicenseVerificationFailure.malformedCode);
    } catch (_) {
      return _failed(LicenseVerificationFailure.invalidPayload);
    }
  }

  Future<LicenseVerificationResult> _verifyPackage(String packageJson) async {
    final decoded = jsonDecode(packageJson);

    if (decoded is! Map<String, dynamic>) {
      return _failed(LicenseVerificationFailure.invalidPayload);
    }

    const expectedKeys = {
      'format',
      'version',
      'activation_key',
      'license_code',
    };

    if (decoded.length != expectedKeys.length ||
        !decoded.keys.toSet().containsAll(expectedKeys)) {
      return _failed(LicenseVerificationFailure.invalidPayload);
    }

    final format = decoded['format'];
    final version = decoded['version'];
    final activationKey = decoded['activation_key'];
    final licenseCode = decoded['license_code'];

    if (format != _packageFormat || version != _packageVersion) {
      return _failed(LicenseVerificationFailure.invalidPayload);
    }

    if (activationKey is! String ||
        !_activationKeyPattern.hasMatch(activationKey) ||
        licenseCode is! String ||
        !licenseCode.startsWith('CMP1.')) {
      return _failed(LicenseVerificationFailure.invalidPayload);
    }

    final verification = await _verifySignedCode(licenseCode);

    if (!verification.isValid) {
      return verification;
    }

    final claims = verification.claims!;

    // The outer package key must match the key covered by the signature.
    if (claims.activationKey == null || claims.activationKey != activationKey) {
      return _failed(LicenseVerificationFailure.invalidPayload);
    }

    return verification;
  }

  Future<LicenseVerificationResult> _verifySignedCode(String code) async {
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
  }

  LicenseVerificationResult _validateClaims(Map<String, dynamic> payload) {
    try {
      const legacyKeys = {
        'v',
        'kid',
        'lid',
        'bn',
        'iat',
        'plan',
        'max_devices',
      };

      const currentKeys = {...legacyKeys, 'ak'};

      final keys = payload.keys.toSet();

      final isLegacy =
          keys.length == legacyKeys.length && keys.containsAll(legacyKeys);

      final isCurrent =
          keys.length == currentKeys.length && keys.containsAll(currentKeys);

      if (!isLegacy && !isCurrent) {
        return _failed(LicenseVerificationFailure.invalidPayload);
      }

      final version = payload['v'];
      final keyId = payload['kid'];
      final licenseId = payload['lid'];
      final businessName = payload['bn'];
      final issuedAt = payload['iat'];
      final plan = payload['plan'];
      final maxDevices = payload['max_devices'];
      final activationKey = payload['ak'];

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

      if (!isLegacy &&
          (activationKey is! String ||
              !_activationKeyPattern.hasMatch(activationKey))) {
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
          activationKey: activationKey as String?,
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
