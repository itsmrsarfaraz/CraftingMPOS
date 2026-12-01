import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/activation/models/license_claims.dart';
import 'package:crafting_mpos/features/activation/repositories/drift_license_activation_repository.dart';

void main() {
  late AppDatabase database;
  late DriftLicenseActivationRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftLicenseActivationRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  LicenseClaims createClaims({
    String licenseId = 'license_12345678',
    String businessName = 'ABC Traders',
    String keyId = 'production_v1',
    int version = 1,
    DateTime? issuedAt,
    int? maxDevices,
  }) {
    return LicenseClaims(
      version: version,
      keyId: keyId,
      licenseId: licenseId,
      businessName: businessName,
      issuedAt: issuedAt ?? DateTime.utc(2026, 11, 30),
      plan: LicensePlan.lifetime,
      maxDevices: maxDevices,
    );
  }

  group('DriftLicenseActivationRepository', () {
    test('Returns null when no activation exists', () async {
      final result = await repository.getActive();

      expect(result, isNull);
    });

    test('Saves and retrieves a lifetime activation', () async {
      final claims = createClaims();
      const code = 'CMP1.payload.signature';

      final saved = await repository.save(
        claims: claims,
        signedLicenseCode: code,
      );

      final retrieved = await repository.getActive();

      expect(retrieved, isNotNull);
      expect(retrieved!.claims.licenseId, claims.licenseId);
      expect(retrieved.claims.businessName, claims.businessName);
      expect(retrieved.claims.keyId, claims.keyId);
      expect(retrieved.claims.version, claims.version);
      expect(
        retrieved.claims.issuedAt.isAtSameMomentAs(claims.issuedAt),
        isTrue,
      );
      expect(retrieved.claims.plan, LicensePlan.lifetime);
      expect(retrieved.claims.maxDevices, isNull);
      expect(retrieved.signedLicenseCode, code);
      expect(retrieved.activatedAt.isAtSameMomentAs(saved.activatedAt), isTrue);
      expect(saved.activatedAt.isUtc, isTrue);
    });

    test('Preserves a configured device limit', () async {
      final claims = createClaims(maxDevices: 5);

      await repository.save(
        claims: claims,
        signedLicenseCode: 'CMP1.payload.signature',
      );

      final retrieved = await repository.getActive();

      expect(retrieved!.claims.maxDevices, 5);
      expect(retrieved.claims.hasUnlimitedDevices, isFalse);
    });

    test('Replaces the previous activation', () async {
      await repository.save(
        claims: createClaims(),
        signedLicenseCode: 'CMP1.first.signature',
      );

      await repository.save(
        claims: createClaims(
          licenseId: 'license_87654321',
          businessName: 'XYZ Stores',
        ),
        signedLicenseCode: 'CMP1.second.signature',
      );

      final retrieved = await repository.getActive();
      final rows = await database.select(database.licenseActivations).get();

      expect(retrieved, isNotNull);
      expect(retrieved!.claims.licenseId, 'license_87654321');
      expect(retrieved.claims.businessName, 'XYZ Stores');
      expect(retrieved.signedLicenseCode, 'CMP1.second.signature');
      expect(rows, hasLength(1));
    });

    test('Preserves the previous activation when replacement fails', () async {
      await repository.save(
        claims: createClaims(),
        signedLicenseCode: 'CMP1.original.signature',
      );

      await expectLater(
        repository.save(
          claims: createClaims(
            licenseId: 'license_87654321',
            businessName: 'X' * 151,
          ),
          signedLicenseCode: 'CMP1.invalid.signature',
        ),
        throwsA(isA<Exception>()),
      );

      final retrieved = await repository.getActive();

      expect(retrieved, isNotNull);
      expect(retrieved!.claims.licenseId, 'license_12345678');
      expect(retrieved.claims.businessName, 'ABC Traders');
      expect(retrieved.signedLicenseCode, 'CMP1.original.signature');
    });

    test('Rejects an empty activation code', () async {
      await expectLater(
        repository.save(claims: createClaims(), signedLicenseCode: '   '),
        throwsArgumentError,
      );
    });

    test('Rejects an activation code exceeding 4096 characters', () async {
      await expectLater(
        repository.save(claims: createClaims(), signedLicenseCode: 'A' * 4097),
        throwsArgumentError,
      );
    });

    test('Deletes the active activation', () async {
      await repository.save(
        claims: createClaims(),
        signedLicenseCode: 'CMP1.payload.signature',
      );

      final deleted = await repository.delete();

      expect(deleted, isTrue);
      expect(await repository.getActive(), isNull);
    });

    test('Returns false when deleting a nonexistent activation', () async {
      final deleted = await repository.delete();

      expect(deleted, isFalse);
    });
  });
}
