enum LicensePlan { lifetime }

class LicenseClaims {
  const LicenseClaims({
    required this.version,
    required this.keyId,
    required this.licenseId,
    required this.businessName,
    required this.issuedAt,
    required this.plan,
    required this.maxDevices,
    this.activationKey,
  });

  final int version;
  final String keyId;
  final String licenseId;
  final String businessName;
  final DateTime issuedAt;
  final LicensePlan plan;

  /// Null means unlimited registered devices.
  final int? maxDevices;

  /// Present in newly issued licenses; absent in legacy licenses.
  final String? activationKey;

  bool get isLifetime => plan == LicensePlan.lifetime;

  bool get hasUnlimitedDevices => maxDevices == null;
}
