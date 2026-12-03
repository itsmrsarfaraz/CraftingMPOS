import '../models/authentication_result.dart';

abstract interface class AuthenticationService {
  Future<AuthenticationResult> authenticate({
    required String username,
    required String password,
  });
}