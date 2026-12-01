import 'license_activation.dart';
import 'license_verification_result.dart';

enum LicenseActivationStatus {
  activated,
  invalidCode,
  businessNameMismatch,
  alreadyActivated,
  notActivated,
  storedLicenseInvalid,
}

class LicenseActivationResult {
  const LicenseActivationResult._({
    required this.status,
    this.activation,
    this.verificationFailure,
  });

  factory LicenseActivationResult.success(LicenseActivation activation) {
    return LicenseActivationResult._(
      status: LicenseActivationStatus.activated,
      activation: activation,
    );
  }

  factory LicenseActivationResult.failed(
    LicenseActivationStatus status, {
    LicenseVerificationFailure? verificationFailure,
  }) {
    return LicenseActivationResult._(
      status: status,
      verificationFailure: verificationFailure,
    );
  }

  final LicenseActivationStatus status;
  final LicenseActivation? activation;
  final LicenseVerificationFailure? verificationFailure;

  bool get isSuccess => status == LicenseActivationStatus.activated;
}
