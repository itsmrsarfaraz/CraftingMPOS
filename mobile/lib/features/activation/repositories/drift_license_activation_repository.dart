import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart' hide LicenseActivation;
import '../models/license_activation.dart';
import '../models/license_claims.dart';
import 'license_activation_repository.dart';

class DriftLicenseActivationRepository implements LicenseActivationRepository {
  DriftLicenseActivationRepository(this._database);

  final AppDatabase _database;

  /// Fixed ID ensures only one active activation per installation.
  static const String _activationId = 'local_activation';

  @override
  Future<LicenseActivation?> getActive() async {
    final query = _database.select(_database.licenseActivations)
      ..where((row) => row.id.equals(_activationId));

    final row = await query.getSingleOrNull();

    if (row == null) {
      return null;
    }

    final plan = switch (row.plan) {
      'lifetime' => LicensePlan.lifetime,
      _ => throw StateError('Stored license plan is unsupported.'),
    };

    return LicenseActivation(
      claims: LicenseClaims(
        version: row.licenseVersion,
        keyId: row.keyId,
        licenseId: row.licenseId,
        businessName: row.businessName,
        issuedAt: row.issuedAt,
        plan: plan,
        maxDevices: row.maxDevices,
      ),
      signedLicenseCode: row.signedLicenseCode,
      activatedAt: row.activatedAt,
    );
  }

  @override
  Future<LicenseActivation> save({
    required LicenseClaims claims,
    required String signedLicenseCode,
  }) async {
    final code = signedLicenseCode.trim();

    if (code.isEmpty || code.length > 4096) {
      throw ArgumentError.value(
        signedLicenseCode,
        'signedLicenseCode',
        'Activation code must contain between 1 and 4096 characters.',
      );
    }

    if (claims.plan != LicensePlan.lifetime) {
      throw ArgumentError.value(
        claims.plan,
        'claims',
        'Unsupported license plan.',
      );
    }

    final now = DateTime.now().toUtc();

    final activatedAt = DateTime.utc(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );

    final activation = LicenseActivation(
      claims: claims,
      signedLicenseCode: code,
      activatedAt: activatedAt,
    );

    await _database.transaction(() async {
      await (_database.delete(
        _database.licenseActivations,
      )..where((row) => row.id.equals(_activationId))).go();

      await _database
          .into(_database.licenseActivations)
          .insert(
            LicenseActivationsCompanion.insert(
              id: _activationId,
              licenseId: claims.licenseId,
              keyId: claims.keyId,
              businessName: claims.businessName,
              signedLicenseCode: code,
              licenseVersion: claims.version,
              issuedAt: claims.issuedAt,
              plan: claims.plan.name,
              maxDevices: Value(claims.maxDevices),
              activatedAt: activatedAt,
            ),
          );
    });

    return activation;
  }

  @override
  Future<bool> delete() async {
    final deleted = await (_database.delete(
      _database.licenseActivations,
    )..where((row) => row.id.equals(_activationId))).go();

    return deleted > 0;
  }
}
