import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

class PasswordHashingService {
  PasswordHashingService({this.iterations = defaultIterations, Random? random})
    : _random = random ?? Random.secure() {
    if (iterations < minimumIterations || iterations > maximumIterations) {
      throw ArgumentError.value(
        iterations,
        'iterations',
        'Must be between $minimumIterations and $maximumIterations.',
      );
    }
  }

  static const int defaultIterations = 600000;
  static const int minimumIterations = 100000;
  static const int maximumIterations = 1000000;
  static const int maximumEncodedHashLength = 128;

  static const int saltLength = 16;
  static const int derivedKeyLength = 32;
  static const int maximumPasswordLength = 1024;

  static const String algorithmIdentifier = 'pbkdf2-sha256';
  static const String formatVersion = 'v=1';

  final int iterations;
  final Random _random;

  Future<String> hashPassword(String password) async {
    _validatePassword(password);

    final salt = List<int>.generate(saltLength, (_) => _random.nextInt(256));

    final derivedKey = await _deriveKey(
      password: password,
      salt: salt,
      iterationCount: iterations,
    );

    final encodedSalt = base64Url.encode(salt).replaceAll('=', '');
    final encodedKey = base64Url.encode(derivedKey).replaceAll('=', '');

    return '$algorithmIdentifier'
        '\$$formatVersion'
        '\$i=$iterations'
        '\$$encodedSalt'
        '\$$encodedKey';
  }

  bool _constantTimeEquals(List<int> first, List<int> second) {
    if (first.length != second.length) {
      return false;
    }

    var difference = 0;

    for (var i = 0; i < first.length; i++) {
      difference |= first[i] ^ second[i];
    }

    return difference == 0;
  }

  Future<bool> verifyPassword({
    required String password,
    required String encodedHash,
  }) async {
    if (password.isEmpty ||
        password.length > maximumPasswordLength ||
        encodedHash.isEmpty ||
        encodedHash.length > maximumEncodedHashLength) {
      return false;
    }

    try {
      final parts = encodedHash.split(r'$');

      if (parts.length != 5 ||
          parts[0] != algorithmIdentifier ||
          parts[1] != formatVersion ||
          !parts[2].startsWith('i=')) {
        return false;
      }

      final iterationCount = int.tryParse(parts[2].substring(2));

      if (iterationCount == null ||
          iterationCount < minimumIterations ||
          iterationCount > maximumIterations) {
        return false;
      }

      final salt = _decodeCanonicalBase64Url(parts[3]);
      final expectedKey = _decodeCanonicalBase64Url(parts[4]);

      if (salt == null ||
          salt.length != saltLength ||
          expectedKey == null ||
          expectedKey.length != derivedKeyLength) {
        return false;
      }

      final actualKey = await _deriveKey(
        password: password,
        salt: salt,
        iterationCount: iterationCount,
      );

      return _constantTimeEquals(expectedKey, actualKey);
    } on FormatException {
      return false;
    } on ArgumentError {
      return false;
    }
  }

  Future<List<int>> _deriveKey({
    required String password,
    required List<int> salt,
    required int iterationCount,
  }) async {
    final algorithm = Pbkdf2.hmacSha256(
      iterations: iterationCount,
      bits: derivedKeyLength * 8,
    );

    final key = await algorithm.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );

    return key.extractBytes();
  }

  List<int>? _decodeCanonicalBase64Url(String value) {
    if (value.isEmpty || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value)) {
      return null;
    }

    final decoded = base64Url.decode(base64Url.normalize(value));
    final canonical = base64Url.encode(decoded).replaceAll('=', '');

    if (canonical != value) {
      return null;
    }

    return decoded;
  }

  void _validatePassword(String password) {
    if (password.isEmpty) {
      throw ArgumentError.value(
        password,
        'password',
        'Password cannot be empty.',
      );
    }

    if (password.length > maximumPasswordLength) {
      throw ArgumentError.value(password, 'password', 'Password is too long.');
    }
  }
}
