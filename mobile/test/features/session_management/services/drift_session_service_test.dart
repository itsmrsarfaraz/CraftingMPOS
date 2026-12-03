import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';
import 'package:crafting_mpos/features/authentication/services/drift_authentication_service.dart';
import 'package:crafting_mpos/features/authentication/services/password_hashing_service.dart';
import 'package:crafting_mpos/features/authorization/services/permission_seeder.dart';
import 'package:crafting_mpos/features/session_management/services/drift_session_service.dart';
import 'package:crafting_mpos/features/setup/models/business_setup_request.dart';
import 'package:crafting_mpos/features/setup/models/business_setup_result.dart';
import 'package:crafting_mpos/features/setup/services/drift_business_setup_service.dart';

void main() {
  late AppDatabase database;
  late PasswordHashingService passwordHashingService;
  late DriftBusinessSetupService setupService;
  late DriftAuthenticationService authenticationService;
  late DriftSessionService sessionService;
  late String dummyPasswordHash;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());

    passwordHashingService = PasswordHashingService(iterations: 100000);

    dummyPasswordHash = await passwordHashingService.hashPassword(
      'CraftingMPOS-Dummy-Password-For-Session-Testing',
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

    sessionService = DriftSessionService(database: database);
  });

  tearDown(() async {
    await database.close();
  });

  Future<BusinessSetupResult> createBusiness() {
    return setupService.setupBusiness(
      const BusinessSetupRequest(
        businessName: 'Session Test Store',
        branchName: 'Main Branch',
        branchCode: 'MAIN',
        ownerUsername: 'storeowner',
        ownerDisplayName: 'Store Owner',
        ownerPassword: 'StrongPassword123!',
      ),
    );
  }

  Future<AuthenticatedUser> createAuthenticatedUser() async {
    await createBusiness();

    final result = await authenticationService.authenticate(
      username: 'storeowner',
      password: 'StrongPassword123!',
    );

    expect(result.isSuccess, isTrue);
    expect(result.user, isNotNull);

    return result.user!;
  }

  group('DriftSessionService', () {
    test('returns null when no saved session exists', () async {
      final session = await sessionService.restoreSession();

      expect(session, isNull);
    });

    test('creates and persists a session without a selected branch', () async {
      final user = await createAuthenticatedUser();

      final session = await sessionService.createSession(user);

      expect(session.user.id, user.id);
      expect(session.activeBranch, isNull);
      expect(session.hasSelectedBranch, isFalse);

      final savedSession = await database
          .select(database.userSessions)
          .getSingleOrNull();

      expect(savedSession, isNotNull);
      expect(savedSession!.id, 'current');
      expect(savedSession.userId, user.id);
      expect(savedSession.activeBranchId, isNull);
    });

    test('restores the saved session with refreshed user data', () async {
      final user = await createAuthenticatedUser();

      await sessionService.createSession(user);

      final restoredSession = await sessionService.restoreSession();

      expect(restoredSession, isNotNull);
      expect(restoredSession!.user.id, user.id);
      expect(restoredSession.user.businessId, user.businessId);
      expect(restoredSession.user.username, 'storeowner');
      expect(restoredSession.user.branches, hasLength(1));
      expect(restoredSession.activeBranch, isNull);
    });

    test('selects and persists an assigned active branch', () async {
      final user = await createAuthenticatedUser();

      await sessionService.createSession(user);

      final selectedBranch = user.branches.single;

      final session = await sessionService.selectBranch(selectedBranch.id);

      expect(session.activeBranch, isNotNull);
      expect(session.activeBranch!.id, selectedBranch.id);
      expect(session.hasSelectedBranch, isTrue);

      final restoredSession = await sessionService.restoreSession();

      expect(restoredSession, isNotNull);
      expect(restoredSession!.activeBranch, isNotNull);
      expect(restoredSession.activeBranch!.id, selectedBranch.id);
    });

    test(
      'rejects an unavailable branch without changing the session',
      () async {
        final user = await createAuthenticatedUser();

        await sessionService.createSession(user);

        final validBranch = user.branches.single;
        await sessionService.selectBranch(validBranch.id);

        await expectLater(
          sessionService.selectBranch('unavailable-branch'),
          throwsA(isA<StateError>()),
        );

        final restoredSession = await sessionService.restoreSession();

        expect(restoredSession, isNotNull);
        expect(restoredSession!.activeBranch!.id, validBranch.id);
      },
    );

    test('removes the saved session on logout', () async {
      final user = await createAuthenticatedUser();

      await sessionService.createSession(user);
      await sessionService.logout();

      final savedSession = await database
          .select(database.userSessions)
          .getSingleOrNull();

      expect(savedSession, isNull);
      expect(await sessionService.restoreSession(), isNull);
    });

    test(
      'invalidates and removes a session when its user becomes inactive',
      () async {
        final user = await createAuthenticatedUser();

        await sessionService.createSession(user);

        await (database.update(database.users)
              ..where((item) => item.id.equals(user.id)))
            .write(const UsersCompanion(isActive: Value(false)));

        final restoredSession = await sessionService.restoreSession();

        expect(restoredSession, isNull);

        final savedSession = await database
            .select(database.userSessions)
            .getSingleOrNull();

        expect(savedSession, isNull);
      },
    );

    test(
      'invalidates a session when its selected branch becomes inactive',
      () async {
        final user = await createAuthenticatedUser();

        await sessionService.createSession(user);

        final branch = user.branches.single;
        await sessionService.selectBranch(branch.id);

        await (database.update(database.branches)
              ..where((item) => item.id.equals(branch.id)))
            .write(const BranchesCompanion(isActive: Value(false)));

        final restoredSession = await sessionService.restoreSession();

        expect(restoredSession, isNull);

        final savedSession = await database
            .select(database.userSessions)
            .getSingleOrNull();

        expect(savedSession, isNull);
      },
    );

    test('removes an invalid session when branch selection detects an inactive user', () async {
      final user = await createAuthenticatedUser();

      await sessionService.createSession(user);

      await (database.update(database.users)
            ..where((item) => item.id.equals(user.id)))
          .write(const UsersCompanion(isActive: Value(false)));

      await expectLater(
        sessionService.selectBranch(user.branches.single.id),
        throwsA(isA<StateError>()),
      );

      final savedSession = await database
          .select(database.userSessions)
          .getSingleOrNull();

      expect(savedSession, isNull);
    });
  });
}
