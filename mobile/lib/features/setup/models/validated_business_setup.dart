final class ValidatedBusinessSetup {
  const ValidatedBusinessSetup({
    required this.businessName,
    required this.currencyCode,
    required this.branchName,
    required this.branchCode,
    required this.ownerUsername,
    required this.ownerDisplayName,
    required this.ownerPassword,
    this.branchAddress,
    this.ownerEmail,
    this.ownerPhone,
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
