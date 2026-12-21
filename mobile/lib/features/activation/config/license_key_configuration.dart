import 'dart:convert';

class LicenseKeyConfiguration {
  LicenseKeyConfiguration._();

  static const String currentKeyId = 'cmp-2026-02';

  static final Map<String, List<int>> trustedPublicKeys =
      Map<String, List<int>>.unmodifiable({
        'cmp-2026-01': List<int>.unmodifiable(
          base64Decode('aS6dpLcmkBFltgcbdzx+y1Hr2BIK8X6EcOwbUO5BPIE='),
        ),
        'cmp-2026-02': List<int>.unmodifiable(
          base64Decode('9kLoA/iqF44AXlgBNA+3YKqXYgVVja23VHwCtnddgAo='),
        ),
      });
}
