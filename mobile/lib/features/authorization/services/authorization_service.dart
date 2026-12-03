import '../../session_management/models/authenticated_session.dart';

abstract interface class AuthorizationService {
  Future<Set<String>> getPermissions(AuthenticatedSession session);

  Future<bool> hasPermission(
    AuthenticatedSession session,
    String permissionSlug,
  );
}
