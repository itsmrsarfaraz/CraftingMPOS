import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/models/authentication_result.dart';
import 'package:crafting_mpos/features/authentication/services/drift_authentication_service.dart';
import 'package:crafting_mpos/features/authentication/services/password_hashing_service.dart';
import 'package:crafting_mpos/features/authorization/services/permission_seeder.dart';
import 'package:crafting_mpos/features/setup/models/business_setup_request.dart';
import 'package:crafting_mpos/features/setup/models/business_setup_result.dart';
import 'package:crafting_mpos/features/setup/services/drift_business_setup_service.dart';

void main() {
  late AppDatabase database;
  late PasswordHashingService passwordHashingService;
  late DriftBusinessSetupService setupService;
  late DriftAuthenticationService authenticationService;
  late String dummyPasswordHash;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());

    passwordHashingService = PasswordHashingService(iterations: 100000);

    dummyPasswordHash = await passwordHashingService.hashPassword(
      'CraftingMPOS-Dummy-Password-For-Authentication-Testing',
    );

    setupService = DriftBusinessSetupService(
      database: database,
      passwordHashingService: passwordHashingService,
      permissionSeeder: PermissionSeeder(database),
      random: Random(42),
    );

    authenticationService = DriftAuthenticationService(
      database: database,
      passwordHashingService: passwordHashingService,
      dummyPasswordHash: dummyPasswordHash,
    );
  });

  tearDown(() async {
    await database.close();
  });

  Future<BusinessSetupResult> createBusiness() {
    return setupService.setupBusiness(
      const BusinessSetupRequest(
        businessName: 'Authentication Test Store',
        branchName: 'Main Branch',
        branchCode: 'MAIN',
        ownerUsername: 'storeowner',
        ownerDisplayName: 'Store Owner',
        ownerPassword: 'StrongPassword123!',
      ),
    );
  }

  group('DriftAuthenticationService', () {
    test('authenticates an active user with valid credentials', () async {
      final setupResult = await createBusiness();

      final result = await authenticationService.authenticate(
        username: ' STOREOWNER ',
        password: 'StrongPassword123!',
      );

      expect(result.isSuccess, isTrue);
      expect(result.failure, isNull);
      expect(result.user, isNotNull);

      final user = result.user!;

      expect(user.id, setupResult.ownerUserId);
      expect(user.businessId, setupResult.businessId);
      expect(user.username, 'storeowner');
      expect(user.displayName, 'Store Owner');

      expect(user.branches, hasLength(1));
      expect(user.branches.single.id, setupResult.branchId);
      expect(user.branches.single.name, 'Main Branch');
      expect(user.branches.single.code, 'MAIN');
    });

    test('rejects an incorrect password', () async {
      await createBusiness();

      final result = await authenticationService.authenticate(
        username: 'storeowner',
        password: 'IncorrectPassword123!',
      );

      expect(result.isSuccess, isFalse);
      expect(result.user, isNull);
      expect(result.failure, AuthenticationFailure.invalidCredentials);
    });

    test('rejects an unknown username', () async {
      await createBusiness();

      final result = await authenticationService.authenticate(
        username: 'unknownuser',
        password: 'StrongPassword123!',
      );

      expect(result.isSuccess, isFalse);
      expect(result.user, isNull);
      expect(result.failure, AuthenticationFailure.invalidCredentials);
    });

    test('rejects an inactive user with valid credentials', () async {
      final setupResult = await createBusiness();

      await (database.update(database.users)
            ..where((user) => user.id.equals(setupResult.ownerUserId)))
          .write(const UsersCompanion(isActive: Value(false)));

      final result = await authenticationService.authenticate(
        username: 'storeowner',
        password: 'StrongPassword123!',
      );

      expect(result.isSuccess, isFalse);
      expect(result.user, isNull);
      expect(result.failure, AuthenticationFailure.accountUnavailable);
    });

    test('rejects a user without an active assigned branch', () async {
      final setupResult = await createBusiness();

      await (database.update(database.branches)
            ..where((branch) => branch.id.equals(setupResult.branchId)))
          .write(const BranchesCompanion(isActive: Value(false)));

      final result = await authenticationService.authenticate(
        username: 'storeowner',
        password: 'StrongPassword123!',
      );

      expect(result.isSuccess, isFalse);
      expect(result.user, isNull);
      expect(result.failure, AuthenticationFailure.noAvailableBranches);
    });

    test('rejects authentication when no business is configured', () async {
      final result = await authenticationService.authenticate(
        username: 'storeowner',
        password: 'StrongPassword123!',
      );

      expect(result.isSuccess, isFalse);
      expect(result.user, isNull);
      expect(result.failure, AuthenticationFailure.businessUnavailable);
    });
  });
}
