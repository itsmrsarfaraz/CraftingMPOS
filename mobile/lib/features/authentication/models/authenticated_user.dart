class AuthenticatedUser {
  const AuthenticatedUser({
    required this.id,
    required this.businessId,
    required this.username,
    required this.displayName,
    required this.branches,
  });

  final String id;
  final String businessId;
  final String username;
  final String displayName;
  final List<AuthenticatedBranch> branches;
}

class AuthenticatedBranch {
  const AuthenticatedBranch({
    required this.id,
    required this.name,
    required this.code,
  });

  final String id;
  final String name;
  final String code;
}