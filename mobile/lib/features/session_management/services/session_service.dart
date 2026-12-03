import '../../authentication/models/authenticated_user.dart';
import '../models/authenticated_session.dart';

abstract interface class SessionService {
  Future<AuthenticatedSession> createSession(AuthenticatedUser user);

  Future<AuthenticatedSession?> restoreSession();

  Future<AuthenticatedSession> selectBranch(String branchId);

  Future<void> logout();
}
