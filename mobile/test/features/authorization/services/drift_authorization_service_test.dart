import 'dart:math';

import 'package:drift/drift.dart' show Expression, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/services/drift_authentication_service.dart';
import 'package:crafting_mpos/features/authentication/services/password_hashing_service.dart';
import 'package:crafting_mpos/features/authorization/data/permission_catalog.dart';
import 'package:crafting_mpos/features/authorization/services/drift_authorization_service.dart';
import 'package:crafting_mpos/features/authorization/services/permission_seeder.dart';
import 'package:crafting_mpos/features/session_management/models/authenticated_session.dart';
import 'package:crafting_mpos/features/session_management/services/drift_session_service.dart';
import 'package:crafting_mpos/features/setup/models/business_setup_request.dart';
import 'package:crafting_mpos/features/setup/services/drift_business_setup_service.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';

void main() {
  late AppDatabase database;
  late DriftBusinessSetupService setupService;
  late DriftAuthenticationService authenticationService;
  late DriftSessionService sessionService;
  late DriftAuthorizationService authorizationService;
  late String ownerRoleId;
  late AuthenticatedSession authenticatedSession;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());

    final passwordHashingService = PasswordHashingService(iterations: 100000);

    setupService = DriftBusinessSetupService(
      database: database,
      passwordHashingService: passwordHashingService,
      permissionSeeder: PermissionSeeder(database),
      random: Random(42),
    );

    authenticationService = DriftAuthenticationService(
      database: database,
      passwordHashingService: passwordHashingService,
      dummyPasswordHash: await passwordHashingService.hashPassword(
        'Authorization-Test-Dummy-Password',
      ),
    );

    sessionService = DriftSessionService(database: database);

    authorizationService = DriftAuthorizationService(database: database);

    final setupResult = await setupService.setupBusiness(
      const BusinessSetupRequest(
        businessName: 'Authorization Test Store',
        branchName: 'Main Branch',
        branchCode: 'MAIN',
        ownerUsername: 'storeowner',
        ownerDisplayName: 'Store Owner',
        ownerPassword: 'StrongPassword123!',
      ),
    );

    ownerRoleId = setupResult.ownerRoleId;

    final authenticationResult = await authenticationService.authenticate(
      username: 'storeowner',
      password: 'StrongPassword123!',
    );

    expect(authenticationResult.isSuccess, isTrue);
    expect(authenticationResult.user, isNotNull);

    await sessionService.createSession(authenticationResult.user!);

    authenticatedSession = await sessionService.selectBranch(
      authenticationResult.user!.branches.single.id,
    );
  });

  tearDown(() async {
    await database.close();
  });

  group('DriftAuthorizationService', () {
    test('grants all catalog permissions to the active Owner role', () async {
      final permissions = await authorizationService.getPermissions(
        authenticatedSession,
      );

      expect(permissions, hasLength(PermissionCatalog.all.length));

      for (final permission in PermissionCatalog.all) {
        expect(
          permissions,
          contains(permission.slug),
          reason: 'Owner should have ${permission.slug}',
        );
      }
    });

    test('checks whether a specific permission is granted', () async {
      expect(
        await authorizationService.hasPermission(
          authenticatedSession,
          'products.create',
        ),
        isTrue,
      );

      expect(
        await authorizationService.hasPermission(
          authenticatedSession,
          'unknown.permission',
        ),
        isFalse,
      );
    });

    test(
      'denies permissions removed from the assigned role immediately',
      () async {
        final permission = PermissionCatalog.all.firstWhere(
          (item) => item.slug == 'products.create',
        );

        await (database.delete(database.rolePermissions)..where(
              (item) => Expression.and([
                item.roleId.equals(ownerRoleId),
                item.permissionId.equals(permission.id),
              ]),
            ))
            .go();

        expect(
          await authorizationService.hasPermission(
            authenticatedSession,
            'products.create',
          ),
          isFalse,
        );
      },
    );

    test('does not grant permissions through an inactive role', () async {
      await (database.update(database.roles)
            ..where((item) => item.id.equals(ownerRoleId)))
          .write(const RolesCompanion(isActive: Value(false)));

      final permissions = await authorizationService.getPermissions(
        authenticatedSession,
      );

      expect(permissions, isEmpty);
    });

    test(
      'denies access after logout even with an old session object',
      () async {
        await sessionService.logout();

        final permissions = await authorizationService.getPermissions(
          authenticatedSession,
        );

        expect(permissions, isEmpty);

        expect(
          await authorizationService.hasPermission(
            authenticatedSession,
            'products.create',
          ),
          isFalse,
        );
      },
    );

    test(
      'denies access when the persisted branch differs from the session',
      () async {
        await (database.update(database.userSessions)
              ..where((item) => item.id.equals('current')))
            .write(const UserSessionsCompanion(activeBranchId: Value(null)));

        final permissions = await authorizationService.getPermissions(
          authenticatedSession,
        );

        expect(permissions, isEmpty);
      },
    );

    test('denies access when the active branch becomes inactive', () async {
      final branchId = authenticatedSession.activeBranchId!;

      await (database.update(database.branches)
            ..where((item) => item.id.equals(branchId)))
          .write(const BranchesCompanion(isActive: Value(false)));

      final permissions = await authorizationService.getPermissions(
        authenticatedSession,
      );

      expect(permissions, isEmpty);
    });

    test(
      'denies access to an active branch not assigned to the user',
      () async {
        const unassignedBranchId = 'unassigned-branch';

        final now = DateTime.now();

        await database
            .into(database.branches)
            .insert(
              BranchesCompanion.insert(
                id: unassignedBranchId,
                businessId: authenticatedSession.user.businessId,
                name: 'Unassigned Branch',
                code: 'UNASSIGNED',
                createdAt: now,
                updatedAt: now,
              ),
            );

        await (database.update(
          database.userSessions,
        )..where((item) => item.id.equals('current'))).write(
          const UserSessionsCompanion(
            activeBranchId: Value(unassignedBranchId),
          ),
        );

        final forgedSession = AuthenticatedSession(
          user: authenticatedSession.user,
          activeBranch: const AuthenticatedBranch(
            id: unassignedBranchId,
            name: 'Unassigned Branch',
            code: 'UNASSIGNED',
          ),
        );

        final permissions = await authorizationService.getPermissions(
          forgedSession,
        );

        expect(permissions, isEmpty);

        expect(
          await authorizationService.hasPermission(
            forgedSession,
            'products.create',
          ),
          isFalse,
        );
      },
    );

    test('denies access when the user becomes inactive', () async {
      await (database.update(database.users)
            ..where((item) => item.id.equals(authenticatedSession.user.id)))
          .write(const UsersCompanion(isActive: Value(false)));

      final permissions = await authorizationService.getPermissions(
        authenticatedSession,
      );

      expect(permissions, isEmpty);
    });

    test('denies an empty permission slug', () async {
      expect(
        await authorizationService.hasPermission(authenticatedSession, '   '),
        isFalse,
      );
    });

    test(
      'denies all permissions when another business exists in the database',
      () async {
        final now = DateTime.now();

        await database
            .into(database.businessSettings)
            .insert(
              BusinessSettingsCompanion.insert(
                id: 'another-business',
                businessName: 'Another Business',
                createdAt: now,
                updatedAt: now,
              ),
            );

        final permissions = await authorizationService.getPermissions(
          authenticatedSession,
        );

        expect(permissions, isEmpty);

        expect(
          await authorizationService.hasPermission(
            authenticatedSession,
            'products.create',
          ),
          isFalse,
        );
      },
    );
  });
}
