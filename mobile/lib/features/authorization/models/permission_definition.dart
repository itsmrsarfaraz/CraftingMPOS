final class PermissionDefinition {
  const PermissionDefinition({
    required this.name,
    required this.slug,
    required this.module,
    required this.description,
  });

  final String name;
  final String slug;
  final String module;
  final String description;

  /// Stable database identifier.
  ///
  /// Permission IDs are intentionally equal to their unique slugs.
  String get id => slug;
}
