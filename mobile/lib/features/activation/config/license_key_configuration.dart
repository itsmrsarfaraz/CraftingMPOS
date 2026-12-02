import 'dart:convert';

class LicenseKeyConfiguration {
  LicenseKeyConfiguration._();

  static const String currentKeyId = 'cmp-2026-01';

  static final Map<String, List<int>> trustedPublicKeys =
      Map<String, List<int>>.unmodifiable({
        currentKeyId: List<int>.unmodifiable(
          base64Decode('aS6dpLcmkBFltgcbdzx+y1Hr2BIK8X6EcOwbUO5BPIE='),
        ),
      });
}
