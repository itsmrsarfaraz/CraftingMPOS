import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../models/authenticated_user.dart';
import '../models/authentication_result.dart';
import 'authentication_service.dart';
import 'password_hashing_service.dart';

class DriftAuthenticationService implements AuthenticationService {
  DriftAuthenticationService({
    required this._database,
    required this._passwordHashingService,
    required this.dummyPasswordHash,
  });

  final String dummyPasswordHash;

  final AppDatabase _database;
  final PasswordHashingService _passwordHashingService;

  @override
  Future<AuthenticationResult> authenticate({
    required String username,
    required String password,
  }) async {
    final normalizedUsername = username.trim().toLowerCase();

    if (normalizedUsername.isEmpty || password.isEmpty) {
      return const AuthenticationResult.failed(
        AuthenticationFailure.invalidCredentials,
      );
    }

    // V1 supports one business per installation.
    final businesses = await _database.getAllBusinessSettings();

    if (businesses.length != 1) {
      return const AuthenticationResult.failed(
        AuthenticationFailure.businessUnavailable,
      );
    }

    final business = businesses.single;

    // Usernames are normalized during business setup.
    final user = await _database.getUserByUsername(
      business.id,
      normalizedUsername,
    );

    if (user == null) {
      await _passwordHashingService.verifyPassword(
        password: password,
        encodedHash: dummyPasswordHash,
      );

      return const AuthenticationResult.failed(
        AuthenticationFailure.invalidCredentials,
      );
    }

    final passwordIsValid = await _passwordHashingService.verifyPassword(
      password: password,
      encodedHash: user.passwordHash,
    );

    if (!passwordIsValid) {
      return const AuthenticationResult.failed(
        AuthenticationFailure.invalidCredentials,
      );
    }

    if (!user.isActive) {
      return const AuthenticationResult.failed(
        AuthenticationFailure.accountUnavailable,
      );
    }

    // Retrieve only assigned, active branches belonging to this business.
    final branchQuery =
        _database.select(_database.branches).join([
          innerJoin(
            _database.userBranches,
            _database.userBranches.branchId.equalsExp(_database.branches.id),
          ),
        ])..where(
          _database.userBranches.userId.equals(user.id) &
              _database.branches.businessId.equals(business.id) &
              _database.branches.isActive.equals(true),
        );

    final branchRows = await branchQuery.get();

    final availableBranches = branchRows
        .map((row) => row.readTable(_database.branches))
        .map(
          (branch) => AuthenticatedBranch(
            id: branch.id,
            name: branch.name,
            code: branch.code,
          ),
        )
        .toList(growable: false);

    if (availableBranches.isEmpty) {
      return const AuthenticationResult.failed(
        AuthenticationFailure.noAvailableBranches,
      );
    }

    final authenticatedUser = AuthenticatedUser(
      id: user.id,
      businessId: user.businessId,
      username: user.username,
      displayName: user.displayName,
      branches: List.unmodifiable(availableBranches),
    );

    return AuthenticationResult.success(authenticatedUser);
  }
}
