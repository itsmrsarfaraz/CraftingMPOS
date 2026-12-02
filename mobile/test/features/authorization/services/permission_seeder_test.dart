import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authorization/data/permission_catalog.dart';
import 'package:crafting_mpos/features/authorization/services/permission_seeder.dart';

void main() {
  late AppDatabase database;
  late PermissionSeeder seeder;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    seeder = PermissionSeeder(database);
  });

  tearDown(() async {
    await database.close();
  });

  group('PermissionCatalog', () {
    test('Contains exactly 47 permissions', () {
      expect(PermissionCatalog.all, hasLength(47));
    });

    test('Contains unique permission slugs', () {
      final slugs = PermissionCatalog.all.map((item) => item.slug).toSet();

      expect(slugs, hasLength(PermissionCatalog.all.length));
    });

    test('Uses stable slug-based permission IDs', () {
      for (final permission in PermissionCatalog.all) {
        expect(permission.id, permission.slug);
      }

      final ids = PermissionCatalog.all.map((item) => item.id).toSet();

      expect(ids, hasLength(PermissionCatalog.all.length));
    });

    test('Every permission has valid metadata', () {
      for (final permission in PermissionCatalog.all) {
        expect(permission.name.length, inInclusiveRange(2, 100));
        expect(permission.slug.length, inInclusiveRange(3, 120));
        expect(permission.module.length, inInclusiveRange(2, 50));
        expect(permission.description, isNotEmpty);
      }
    });
  });

  group('PermissionSeeder', () {
    test('Inserts every catalog permission', () async {
      final result = await seeder.seed();

      final permissions = await database.getAllPermissions();

      expect(permissions, hasLength(47));
      expect(result, hasLength(47));

      for (final definition in PermissionCatalog.all) {
        final permission = permissions.singleWhere(
          (item) => item.slug == definition.slug,
        );

        expect(permission.id, definition.id);
        expect(permission.name, definition.name);
        expect(permission.module, definition.module);
        expect(permission.description, definition.description);
        expect(result[definition.slug], definition.id);
      }
    });

    test('Repeated seeding does not create duplicate permissions', () async {
      await seeder.seed();
      await seeder.seed();
      await seeder.seed();

      final permissions = await database.getAllPermissions();

      expect(permissions, hasLength(47));
    });

    test('Preserves existing permission IDs and metadata', () async {
      final originalCreatedAt = DateTime.utc(2026, 1, 1);

      await database.createPermission(
        PermissionsCompanion.insert(
          id: 'legacy-products-view',
          name: 'Legacy Product Viewer',
          slug: 'products.view',
          module: 'Legacy Products',
          description: const Value('Existing permission metadata.'),
          createdAt: originalCreatedAt,
        ),
      );

      final result = await seeder.seed();

      final existing =
          await (database.select(
                database.permissions,
              )..where((permission) => permission.slug.equals('products.view')))
              .getSingle();

      expect(existing.id, 'legacy-products-view');
      expect(existing.name, 'Legacy Product Viewer');
      expect(existing.module, 'Legacy Products');
      expect(existing.description, 'Existing permission metadata.');
      expect(existing.createdAt.isAtSameMomentAs(originalCreatedAt), isTrue);

      expect(result['products.view'], 'legacy-products-view');

      final permissions = await database.getAllPermissions();

      expect(permissions, hasLength(47));
    });

    test('Preserves existing role-permission assignments', () async {
      final now = DateTime.utc(2026, 1, 1);

      await database.createBusinessSettings(
        BusinessSettingsCompanion.insert(
          id: 'business-001',
          businessName: 'Test Business',
          createdAt: now,
          updatedAt: now,
        ),
      );

      await database.createRole(
        RolesCompanion.insert(
          id: 'role-001',
          businessId: 'business-001',
          name: 'Cashier',
          slug: 'cashier',
          createdAt: now,
          updatedAt: now,
        ),
      );

      await database.createPermission(
        PermissionsCompanion.insert(
          id: 'legacy-products-view',
          name: 'Legacy Product Viewer',
          slug: 'products.view',
          module: 'Products',
          createdAt: now,
        ),
      );

      await database.assignPermissionToRole(
        RolePermissionsCompanion.insert(
          roleId: 'role-001',
          permissionId: 'legacy-products-view',
          createdAt: now,
        ),
      );

      await seeder.seed();
      await seeder.seed();

      final assignments = await database.getPermissionsForRole('role-001');

      expect(assignments, hasLength(1));
      expect(assignments.single.permissionId, 'legacy-products-view');

      final hasPermission = await database.roleHasPermission(
        'role-001',
        'legacy-products-view',
      );

      expect(hasPermission, isTrue);
    });

    test('Returns an immutable slug-to-ID mapping', () async {
      final result = await seeder.seed();

      expect(result['products.view'], 'products.view');
      expect(result['dashboard.view'], 'dashboard.view');

      expect(
        () => result['custom.permission'] = 'custom.permission',
        throwsUnsupportedError,
      );
    });
  });
}
