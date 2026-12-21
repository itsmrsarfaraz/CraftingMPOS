import '../models/license_activation_result.dart';
import '../repositories/license_activation_repository.dart';
import 'license_verifier.dart';

class LicenseKeyActivationService {
  LicenseKeyActivationService({
    required this._verifier,
    required this._repository,
  });

  final LicenseVerifier _verifier;
  final LicenseActivationRepository _repository;

  Future<LicenseActivationResult> activate({
    required String packageJson,
    required String activationKey,
    required String businessName,
  }) async {
    final existing = await _repository.getActive();

    if (existing != null) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.alreadyActivated,
      );
    }

    final verification = await _verifier.verify(packageJson);

    if (!verification.isValid) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.invalidCode,
        verificationFailure: verification.failure,
      );
    }

    final claims = verification.claims!;

    final enteredKey = activationKey.trim().toUpperCase().replaceAll(' ', '');

    if (claims.activationKey == null ||
        enteredKey.isEmpty ||
        enteredKey != claims.activationKey) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.invalidCode,
      );
    }

    if (claims.businessName.trim().toLowerCase() !=
        businessName.trim().toLowerCase()) {
      return LicenseActivationResult.failed(
        LicenseActivationStatus.businessNameMismatch,
      );
    }

    final saved = await _repository.save(
      claims: claims,
      signedLicenseCode: packageJson.trim(),
    );

    return LicenseActivationResult.success(saved);
  }
}
