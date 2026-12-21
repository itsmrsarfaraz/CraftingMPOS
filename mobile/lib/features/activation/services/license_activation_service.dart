import '../models/license_activation.dart';
import '../models/license_activation_result.dart';
import '../models/license_claims.dart';
import '../repositories/license_activation_repository.dart';
import 'license_verifier.dart';

class LicenseActivationService {
  LicenseActivationService({
    required this._verifier,
    required this._repository,
  });

  final LicenseVerifier _verifier;
  final LicenseActivationRepository _repository;

  /// Activates a legacy CMP1 license.
  ///
  /// Keep this signature unchanged for compatibility with existing tests.
  Future<LicenseActivationResult> activate({
    required String activationCode,
    required String businessName,
  }) async {
    final existing = await _repository.getActive();

    if (existing != null) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.alreadyActivated,
      );
    }

    final verification = await _verifier.verify(activationCode);

    if (!verification.isValid) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.invalidCode,
        verificationFailure: verification.failure,
      );
    }

    final claims = verification.claims!;

    // New licenses must use the short-key activation workflow.
    if (claims.activationKey != null) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.invalidCode,
      );
    }

    if (!_businessNamesMatch(claims.businessName, businessName)) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.businessNameMismatch,
      );
    }

    final saved = await _repository.save(
      claims: claims,
      signedLicenseCode: activationCode.trim(),
    );

    return LicenseActivationResult.success(saved);
  }

  /// Re-verifies the locally stored license.
  Future<LicenseActivationResult> getActiveActivation() async {
    final stored = await _repository.getActive();

    if (stored == null) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.notActivated,
      );
    }

    final verification = await _verifier.verify(stored.signedLicenseCode);

    if (!verification.isValid) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.storedLicenseInvalid,
        verificationFailure: verification.failure,
      );
    }

    final verifiedClaims = verification.claims!;

    if (!_claimsMatch(stored.claims, verifiedClaims)) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.storedLicenseInvalid,
      );
    }

    return LicenseActivationResult.success(
      LicenseActivation(
        claims: verifiedClaims,
        signedLicenseCode: stored.signedLicenseCode,
        activatedAt: stored.activatedAt,
      ),
    );
  }

  bool _businessNamesMatch(String licensedName, String enteredName) {
    return _normalizeBusinessName(licensedName) ==
        _normalizeBusinessName(enteredName);
  }

  String _normalizeBusinessName(String value) {
    return value.trim().toLowerCase();
  }

  bool _claimsMatch(LicenseClaims stored, LicenseClaims verified) {
    return stored.version == verified.version &&
        stored.keyId == verified.keyId &&
        stored.licenseId == verified.licenseId &&
        stored.businessName == verified.businessName &&
        stored.issuedAt.isAtSameMomentAs(verified.issuedAt) &&
        stored.plan == verified.plan &&
        stored.maxDevices == verified.maxDevices;
  }
}
