import '../../authentication/models/authenticated_user.dart';

class AuthenticatedSession {
  const AuthenticatedSession({required this.user, required this.activeBranch});

  final AuthenticatedUser user;
  final AuthenticatedBranch? activeBranch;

  String? get activeBranchId => activeBranch?.id;

  bool get hasSelectedBranch => activeBranch != null;
}
