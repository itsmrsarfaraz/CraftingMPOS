final class BusinessSetupRequest {
  const BusinessSetupRequest({
    required this.businessName,
    required this.branchName,
    required this.branchCode,
    required this.ownerUsername,
    required this.ownerDisplayName,
    required this.ownerPassword,
    this.branchAddress,
    this.ownerEmail,
    this.ownerPhone,
    this.currencyCode = 'PKR',
  });

  final String businessName;
  final String currencyCode;

  final String branchName;
  final String branchCode;
  final String? branchAddress;

  final String ownerUsername;
  final String ownerDisplayName;
  final String? ownerEmail;
  final String? ownerPhone;
  final String ownerPassword;
}
