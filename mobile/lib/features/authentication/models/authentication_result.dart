import 'authenticated_user.dart';

enum AuthenticationFailure {
  invalidCredentials,
  accountUnavailable,
  noAvailableBranches,
  businessUnavailable,
}

class AuthenticationResult {
  const AuthenticationResult._({
    required this.user,
    required this.failure,
  });

  const AuthenticationResult.success(AuthenticatedUser user)
      : this._(
          user: user,
          failure: null,
        );

  const AuthenticationResult.failed(AuthenticationFailure failure)
      : this._(
          user: null,
          failure: failure,
        );

  final AuthenticatedUser? user;
  final AuthenticationFailure? failure;

  bool get isSuccess => user != null;
}