import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/services/password_hashing_service.dart';
import 'package:crafting_mpos/features/authorization/data/permission_catalog.dart';
import 'package:crafting_mpos/features/authorization/services/permission_seeder.dart';
import 'package:crafting_mpos/features/setup/models/business_setup_request.dart';
import 'package:crafting_mpos/features/setup/services/drift_business_setup_service.dart';

void main() {
  late AppDatabase database;
  late PasswordHashingService passwordHashingService;
  late DriftBusinessSetupService service;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());

    passwordHashingService = PasswordHashingService(iterations: 100000);

    service = DriftBusinessSetupService(
      database: database,
      passwordHashingService: passwordHashingService,
      permissionSeeder: PermissionSeeder(database),
      random: Random(42),
    );
  });

  tearDown(() async {
    await database.close();
  });

  group('DriftBusinessSetupService', () {
    test(
      'creates business, branch, owner and full owner permissions',
      () async {
        const password = 'StrongPassword123!';

        final result = await service.setupBusiness(
          const BusinessSetupRequest(
            businessName: '  Crafting Store  ',
            currencyCode: 'pkr',
            branchName: '  Main Branch  ',
            branchCode: ' main ',
            branchAddress: ' Islamabad ',
            ownerUsername: ' SARFARAZ ',
            ownerDisplayName: ' Sarfaraz Shah ',
            ownerEmail: ' sarfaraz@example.com ',
            ownerPhone: ' 03001234567 ',
            ownerPassword: password,
          ),
        );

        // Verify business creation and normalization.
        final businesses = await database.getAllBusinessSettings();

        expect(businesses, hasLength(1));
        expect(businesses.first.id, result.businessId);
        expect(businesses.first.businessName, 'Crafting Store');
        expect(businesses.first.currencyCode, 'PKR');

        // Verify branch creation and normalization.
        final branches = await database.getBranchesForBusiness(
          result.businessId,
        );

        expect(branches, hasLength(1));
        expect(branches.first.id, result.branchId);
        expect(branches.first.name, 'Main Branch');
        expect(branches.first.code, 'MAIN');
        expect(branches.first.address, 'Islamabad');

        // Verify owner creation and normalization.
        final owner = await database.getUserByUsername(
          result.businessId,
          'sarfaraz',
        );

        expect(owner, isNotNull);
        expect(owner!.id, result.ownerUserId);
        expect(owner.displayName, 'Sarfaraz Shah');
        expect(owner.email, 'sarfaraz@example.com');
        expect(owner.phone, '03001234567');
        expect(owner.passwordHash, isNot(password));

        // Verify the stored password hash.
        expect(
          await passwordHashingService.verifyPassword(
            password: password,
            encodedHash: owner.passwordHash,
          ),
          isTrue,
        );

        // Verify Owner role creation.
        final ownerRole = await database.getRoleBySlug(
          result.businessId,
          'owner',
        );

        expect(ownerRole, isNotNull);
        expect(ownerRole!.id, result.ownerRoleId);
        expect(ownerRole.name, 'Owner');
        expect(ownerRole.isSystem, isTrue);
        expect(ownerRole.isActive, isTrue);

        // Verify all catalog permissions are assigned.
        final assignedPermissions = await database.getPermissionsForRole(
          result.ownerRoleId,
        );

        expect(assignedPermissions, hasLength(PermissionCatalog.all.length));

        final assignedPermissionIds = assignedPermissions
            .map((assignment) => assignment.permissionId)
            .toSet();

        expect(assignedPermissionIds, hasLength(PermissionCatalog.all.length));

        for (final permission in PermissionCatalog.all) {
          expect(
            assignedPermissionIds,
            contains(permission.slug),
            reason: 'Owner must have ${permission.slug}',
          );
        }

        // Verify owner-role assignment.
        final userRoles = await database.select(database.userRoles).get();

        expect(userRoles, hasLength(1));
        expect(userRoles.first.userId, result.ownerUserId);
        expect(userRoles.first.roleId, result.ownerRoleId);

        // Verify owner-branch assignment.
        final userBranches = await database.select(database.userBranches).get();

        expect(userBranches, hasLength(1));
        expect(userBranches.first.userId, result.ownerUserId);
        expect(userBranches.first.branchId, result.branchId);
      },
    );

    test('rejects a second business setup', () async {
      const request = BusinessSetupRequest(
        businessName: 'First Store',
        branchName: 'Main Branch',
        branchCode: 'MAIN',
        ownerUsername: 'owner',
        ownerDisplayName: 'Store Owner',
        ownerPassword: 'StrongPassword123!',
      );

      await service.setupBusiness(request);

      await expectLater(
        service.setupBusiness(
          const BusinessSetupRequest(
            businessName: 'Second Store',
            branchName: 'Second Branch',
            branchCode: 'SECOND',
            ownerUsername: 'secondowner',
            ownerDisplayName: 'Second Owner',
            ownerPassword: 'AnotherStrongPassword123!',
          ),
        ),
        throwsA(isA<StateError>()),
      );

      final businesses = await database.getAllBusinessSettings();
      expect(businesses, hasLength(1));
      expect(businesses.single.businessName, 'First Store');

      final branches = await database.getBranchesForBusiness(
        businesses.single.id,
      );
      expect(branches, hasLength(1));

      final users = await database.getUsersForBusiness(businesses.single.id);
      expect(users, hasLength(1));
    });

    test(
      'rolls back all business records when branch creation fails',
      () async {
        // Force branch insertion to fail after the business is created.
        await database.customStatement('''
        CREATE TRIGGER fail_branch_insert
        BEFORE INSERT ON branches
        BEGIN
          SELECT RAISE(ABORT, 'Simulated branch insertion failure');
        END;
      ''');

        await expectLater(
          service.setupBusiness(
            const BusinessSetupRequest(
              businessName: 'Rollback Store',
              branchName: 'Main Branch',
              branchCode: 'MAIN',
              ownerUsername: 'rollbackowner',
              ownerDisplayName: 'Rollback Owner',
              ownerPassword: 'StrongPassword123!',
            ),
          ),
          throwsA(isA<Exception>()),
        );

        // All business-specific records must be rolled back.
        expect(await database.getAllBusinessSettings(), isEmpty);
        expect(await database.select(database.branches).get(), isEmpty);
        expect(await database.select(database.users).get(), isEmpty);
        expect(await database.select(database.roles).get(), isEmpty);
        expect(await database.select(database.rolePermissions).get(), isEmpty);
        expect(await database.select(database.userRoles).get(), isEmpty);
        expect(await database.select(database.userBranches).get(), isEmpty);

        // Global permissions are seeded separately and intentionally remain.
        expect(
          await database.select(database.permissions).get(),
          hasLength(PermissionCatalog.all.length),
        );
      },
    );

    test('rejects invalid input before writing to the database', () async {
      final invalidRequests = [
        const BusinessSetupRequest(
          businessName: 'X',
          branchName: 'Main Branch',
          branchCode: 'MAIN',
          ownerUsername: 'owner',
          ownerDisplayName: 'Store Owner',
          ownerPassword: 'StrongPassword123!',
        ),
        const BusinessSetupRequest(
          businessName: 'Valid Store',
          currencyCode: 'INVALID',
          branchName: 'Main Branch',
          branchCode: 'MAIN',
          ownerUsername: 'owner',
          ownerDisplayName: 'Store Owner',
          ownerPassword: 'StrongPassword123!',
        ),
        const BusinessSetupRequest(
          businessName: 'Valid Store',
          branchName: 'Main Branch',
          branchCode: 'MAIN',
          ownerUsername: 'ab',
          ownerDisplayName: 'Store Owner',
          ownerPassword: 'StrongPassword123!',
        ),
        const BusinessSetupRequest(
          businessName: 'Valid Store',
          branchName: 'Main Branch',
          branchCode: 'MAIN',
          ownerUsername: 'owner',
          ownerDisplayName: 'Store Owner',
          ownerPassword: '',
        ),
      ];

      for (final request in invalidRequests) {
        await expectLater(service.setupBusiness(request), throwsArgumentError);
      }

      expect(await database.getAllBusinessSettings(), isEmpty);
      expect(await database.select(database.branches).get(), isEmpty);
      expect(await database.select(database.users).get(), isEmpty);
      expect(await database.select(database.roles).get(), isEmpty);

      // Validation must happen before permission seeding.
      expect(await database.select(database.permissions).get(), isEmpty);
    });

    test('generates correctly formatted unique entity IDs', () async {
      final result = await service.setupBusiness(
        const BusinessSetupRequest(
          businessName: 'Identifier Test Store',
          branchName: 'Main Branch',
          branchCode: 'MAIN',
          ownerUsername: 'identifierowner',
          ownerDisplayName: 'Identifier Owner',
          ownerPassword: 'StrongPassword123!',
        ),
      );

      final ids = [
        result.businessId,
        result.branchId,
        result.ownerUserId,
        result.ownerRoleId,
      ];

      final expectedPrefixes = ['business', 'branch', 'user', 'role'];

      for (var index = 0; index < ids.length; index++) {
        expect(
          ids[index],
          matches(RegExp('^${expectedPrefixes[index]}-[0-9a-f]{32}\$')),
        );
      }

      expect(ids.toSet(), hasLength(4));
    });

    test('generates correctly formatted unique entity IDs', () async {
      final result = await service.setupBusiness(
        const BusinessSetupRequest(
          businessName: 'ID Test Store',
          branchName: 'Main Branch',
          branchCode: 'MAIN',
          ownerUsername: 'idowner',
          ownerDisplayName: 'ID Test Owner',
          ownerPassword: 'StrongPassword123!',
        ),
      );

      final ids = [
        result.businessId,
        result.branchId,
        result.ownerUserId,
        result.ownerRoleId,
      ];

      expect(result.businessId, matches(RegExp(r'^business-[0-9a-f]{32}$')));
      expect(result.branchId, matches(RegExp(r'^branch-[0-9a-f]{32}$')));
      expect(result.ownerUserId, matches(RegExp(r'^user-[0-9a-f]{32}$')));
      expect(result.ownerRoleId, matches(RegExp(r'^role-[0-9a-f]{32}$')));

      expect(ids.toSet(), hasLength(4));
    });

    test('normalizes blank optional fields to null', () async {
      await service.setupBusiness(
        const BusinessSetupRequest(
          businessName: 'Optional Fields Store',
          branchName: 'Main Branch',
          branchCode: 'MAIN',
          branchAddress: '   ',
          ownerUsername: 'optionalowner',
          ownerDisplayName: 'Optional Fields Owner',
          ownerEmail: '   ',
          ownerPhone: '',
          ownerPassword: 'StrongPassword123!',
        ),
      );

      final branches = await database.select(database.branches).get();
      final users = await database.select(database.users).get();

      expect(branches, hasLength(1));
      expect(branches.single.address, isNull);

      expect(users, hasLength(1));
      expect(users.single.email, isNull);
      expect(users.single.phone, isNull);
    });

    test(
      'uses existing database permission IDs for owner assignments',
      () async {
        const customPermissionId = 'custom-products-create-permission';

        await database
            .into(database.permissions)
            .insert(
              PermissionsCompanion.insert(
                id: customPermissionId,
                name: 'Create Products',
                slug: 'products.create',
                module: 'products',
                createdAt: DateTime(2026, 1, 1),
              ),
            );

        final result = await service.setupBusiness(
          const BusinessSetupRequest(
            businessName: 'Permission ID Store',
            branchName: 'Main Branch',
            branchCode: 'MAIN',
            ownerUsername: 'permissionowner',
            ownerDisplayName: 'Permission Owner',
            ownerPassword: 'StrongPassword123!',
          ),
        );

        final ownerPermissions = await database.getPermissionsForRole(
          result.ownerRoleId,
        );

        final productCreateAssignment = ownerPermissions.singleWhere(
          (assignment) => assignment.permissionId == customPermissionId,
        );

        expect(productCreateAssignment.permissionId, customPermissionId);
        expect(ownerPermissions, hasLength(PermissionCatalog.all.length));
      },
    );
  });
}
