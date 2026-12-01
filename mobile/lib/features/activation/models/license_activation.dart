import 'license_claims.dart';

class LicenseActivation {
  const LicenseActivation({
    required this.claims,
    required this.signedLicenseCode,
    required this.activatedAt,
  });

  final LicenseClaims claims;

  /// Original signed code, retained for offline verification.
  final String signedLicenseCode;

  final DateTime activatedAt;
}
