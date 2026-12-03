import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../authentication/models/authenticated_user.dart';
import '../models/authenticated_session.dart';
import 'session_service.dart';

class DriftSessionService implements SessionService {
  DriftSessionService({required this._database});

  static const String _currentSessionId = 'current';

  final AppDatabase _database;

  @override
  Future<AuthenticatedSession> createSession(AuthenticatedUser user) async {
    return _database.transaction(() async {
      final currentUser = await _loadAuthenticatedUser(user.id);

      if (currentUser == null || currentUser.businessId != user.businessId) {
        throw StateError('The authenticated user is no longer available.');
      }

      final now = DateTime.now();

      await _database
          .into(_database.userSessions)
          .insertOnConflictUpdate(
            UserSessionsCompanion.insert(
              id: _currentSessionId,
              userId: currentUser.id,
              activeBranchId: const Value(null),
              createdAt: now,
              updatedAt: now,
            ),
          );

      return AuthenticatedSession(user: currentUser, activeBranch: null);
    });
  }

  @override
  Future<AuthenticatedSession?> restoreSession() async {
    return _database.transaction(() async {
      final savedSession =
          await (_database.select(_database.userSessions)
                ..where((session) => session.id.equals(_currentSessionId)))
              .getSingleOrNull();

      if (savedSession == null) {
        return null;
      }

      final user = await _loadAuthenticatedUser(savedSession.userId);

      if (user == null) {
        await _deleteCurrentSession();
        return null;
      }

      AuthenticatedBranch? activeBranch;

      if (savedSession.activeBranchId != null) {
        for (final branch in user.branches) {
          if (branch.id == savedSession.activeBranchId) {
            activeBranch = branch;
            break;
          }
        }

        if (activeBranch == null) {
          await _deleteCurrentSession();
          return null;
        }
      }

      return AuthenticatedSession(user: user, activeBranch: activeBranch);
    });
  }

  @override
  Future<AuthenticatedSession> selectBranch(String branchId) async {
    final result = await _database.transaction(() async {
      final savedSession =
          await (_database.select(_database.userSessions)
                ..where((session) => session.id.equals(_currentSessionId)))
              .getSingleOrNull();

      if (savedSession == null) {
        return (session: null, error: 'No active session exists.');
      }

      final user = await _loadAuthenticatedUser(savedSession.userId);

      if (user == null) {
        await _deleteCurrentSession();

        return (
          session: null,
          error: 'The authenticated user is no longer available.',
        );
      }

      AuthenticatedBranch? selectedBranch;

      for (final branch in user.branches) {
        if (branch.id == branchId) {
          selectedBranch = branch;
          break;
        }
      }

      if (selectedBranch == null) {
        return (
          session: null,
          error: 'The selected branch is unavailable to this user.',
        );
      }

      await (_database.update(
        _database.userSessions,
      )..where((session) => session.id.equals(_currentSessionId))).write(
        UserSessionsCompanion(
          activeBranchId: Value(selectedBranch.id),
          updatedAt: Value(DateTime.now()),
        ),
      );

      return (
        session: AuthenticatedSession(user: user, activeBranch: selectedBranch),
        error: null,
      );
    });

    if (result.error != null) {
      throw StateError(result.error!);
    }

    return result.session!;
  }

  @override
  Future<void> logout() async {
    await _deleteCurrentSession();
  }

  Future<void> _deleteCurrentSession() {
    return (_database.delete(
      _database.userSessions,
    )..where((session) => session.id.equals(_currentSessionId))).go();
  }

  Future<AuthenticatedUser?> _loadAuthenticatedUser(String userId) async {
    final businesses = await _database.getAllBusinessSettings();

    if (businesses.length != 1) {
      return null;
    }

    final user = await (_database.select(
      _database.users,
    )..where((item) => item.id.equals(userId))).getSingleOrNull();

    if (user == null ||
        !user.isActive ||
        user.businessId != businesses.single.id) {
      return null;
    }

    final branchQuery =
        _database.select(_database.branches).join([
          innerJoin(
            _database.userBranches,
            _database.userBranches.branchId.equalsExp(_database.branches.id),
          ),
        ])..where(
          _database.userBranches.userId.equals(user.id) &
              _database.branches.businessId.equals(user.businessId) &
              _database.branches.isActive.equals(true),
        );

    final branchRows = await branchQuery.get();

    final branches = branchRows
        .map((row) => row.readTable(_database.branches))
        .map(
          (branch) => AuthenticatedBranch(
            id: branch.id,
            name: branch.name,
            code: branch.code,
          ),
        )
        .toList(growable: false);

    if (branches.isEmpty) {
      return null;
    }

    return AuthenticatedUser(
      id: user.id,
      businessId: user.businessId,
      username: user.username,
      displayName: user.displayName,
      branches: List.unmodifiable(branches),
    );
  }
}
