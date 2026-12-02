import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../data/permission_catalog.dart';

final class PermissionSeeder {
  PermissionSeeder(this._database);

  final AppDatabase _database;

  /// Ensures every catalog permission exists in the database.
  ///
  /// Returns a map of permission slug to its actual database ID.
  /// Existing records are preserved, including their IDs and metadata.
  Future<Map<String, String>> seed() {
    return _database.transaction(() async {
      final existingPermissions = await _database
          .select(_database.permissions)
          .get();

      final permissionIds = <String, String>{
        for (final permission in existingPermissions)
          permission.slug: permission.id,
      };

      final now = DateTime.now();

      for (final definition in PermissionCatalog.all) {
        if (permissionIds.containsKey(definition.slug)) {
          continue;
        }

        await _database
            .into(_database.permissions)
            .insert(
              PermissionsCompanion.insert(
                id: definition.id,
                name: definition.name,
                slug: definition.slug,
                module: definition.module,
                description: Value(definition.description),
                createdAt: now,
              ),
            );

        permissionIds[definition.slug] = definition.id;
      }

      return Map.unmodifiable(permissionIds);
    });
  }
}
