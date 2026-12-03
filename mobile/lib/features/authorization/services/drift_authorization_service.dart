import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../session_management/models/authenticated_session.dart';
import 'authorization_service.dart';

final class DriftAuthorizationService implements AuthorizationService {
  DriftAuthorizationService({required this.database});

  static const String _currentSessionId = 'current';

  final AppDatabase database;

  @override
  Future<Set<String>> getPermissions(AuthenticatedSession session) {
    return database.transaction(() async {
      if (!await _hasValidContext(session)) {
        return const <String>{};
      }

      final query =
          database.select(database.permissions).join([
            innerJoin(
              database.rolePermissions,
              database.rolePermissions.permissionId.equalsExp(
                database.permissions.id,
              ),
            ),
            innerJoin(
              database.userRoles,
              database.userRoles.roleId.equalsExp(
                database.rolePermissions.roleId,
              ),
            ),
            innerJoin(
              database.roles,
              database.roles.id.equalsExp(database.userRoles.roleId),
            ),
          ])..where(
            Expression.and([
              database.userRoles.userId.equals(session.user.id),
              database.roles.businessId.equals(session.user.businessId),
              database.roles.isActive.equals(true),
            ]),
          );

      final rows = await query.get();

      return Set.unmodifiable(
        rows.map((row) => row.readTable(database.permissions).slug),
      );
    });
  }

  @override
  Future<bool> hasPermission(
    AuthenticatedSession session,
    String permissionSlug,
  ) async {
    if (permissionSlug.trim().isEmpty) {
      return false;
    }

    final permissions = await getPermissions(session);
    return permissions.contains(permissionSlug);
  }

  Future<bool> _hasValidContext(AuthenticatedSession session) async {
    final businesses = await database.select(database.businessSettings).get();

    if (businesses.length != 1) {
      return false;
    }

    final businessId = businesses.single.id;

    if (session.user.businessId != businessId || !session.hasSelectedBranch) {
      return false;
    }

    final savedSession = await (database.select(
      database.userSessions,
    )..where((item) => item.id.equals(_currentSessionId))).getSingleOrNull();

    if (savedSession == null ||
        savedSession.userId != session.user.id ||
        savedSession.activeBranchId != session.activeBranchId) {
      return false;
    }

    final user = await (database.select(
      database.users,
    )..where((item) => item.id.equals(session.user.id))).getSingleOrNull();

    if (user == null || !user.isActive || user.businessId != businessId) {
      return false;
    }

    final branch =
        await (database.select(database.branches)
              ..where((item) => item.id.equals(session.activeBranchId!)))
            .getSingleOrNull();

    if (branch == null || !branch.isActive || branch.businessId != businessId) {
      return false;
    }

    final assignment =
        await (database.select(database.userBranches)..where(
              (item) => Expression.and([
                item.userId.equals(user.id),
                item.branchId.equals(branch.id),
              ]),
            ))
            .getSingleOrNull();

    return assignment != null;
  }
}
