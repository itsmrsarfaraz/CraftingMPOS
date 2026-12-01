import 'license_claims.dart';

enum LicenseVerificationFailure {
  malformedCode,
  unknownSigningKey,
  invalidSignature,
  unsupportedVersion,
  invalidPayload,
}

class LicenseVerificationResult {
  const LicenseVerificationResult._({this.claims, this.failure});

  factory LicenseVerificationResult.success(LicenseClaims claims) {
    return LicenseVerificationResult._(claims: claims);
  }

  factory LicenseVerificationResult.failed(LicenseVerificationFailure failure) {
    return LicenseVerificationResult._(failure: failure);
  }

  final LicenseClaims? claims;
  final LicenseVerificationFailure? failure;

  bool get isValid => claims != null && failure == null;
}
