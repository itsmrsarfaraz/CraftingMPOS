import '../models/license_activation.dart';
import '../models/license_claims.dart';

abstract interface class LicenseActivationRepository {
  Future<LicenseActivation?> getActive();

  Future<LicenseActivation> save({
    required LicenseClaims claims,
    required String signedLicenseCode,
  });

  Future<bool> delete();
}
