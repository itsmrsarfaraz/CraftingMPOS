final class BusinessSetupResult {
  const BusinessSetupResult({
    required this.businessId,
    required this.branchId,
    required this.ownerUserId,
    required this.ownerRoleId,
  });

  final String businessId;
  final String branchId;
  final String ownerUserId;
  final String ownerRoleId;
}
