import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crafting_mpos/features/authentication/services/password_hashing_service.dart';

void main() {
  late PasswordHashingService service;

  setUp(() {
    service = PasswordHashingService(iterations: 100000);
  });

  group('PasswordHashingService', () {
    test('generates a versioned PBKDF2 hash', () async {
      final hash = await service.hashPassword('StrongPassword123!');

      final parts = hash.split(r'$');

      expect(parts, hasLength(5));
      expect(parts[0], 'pbkdf2-sha256');
      expect(parts[1], 'v=1');
      expect(parts[2], 'i=100000');
      expect(parts[3], isNotEmpty);
      expect(parts[4], isNotEmpty);
    });

    test('generates different hashes for the same password', () async {
      const password = 'StrongPassword123!';

      final firstHash = await service.hashPassword(password);
      final secondHash = await service.hashPassword(password);

      expect(firstHash, isNot(secondHash));
    });

    test('verifies the correct password', () async {
      const password = 'StrongPassword123!';
      final hash = await service.hashPassword(password);

      final result = await service.verifyPassword(
        password: password,
        encodedHash: hash,
      );

      expect(result, isTrue);
    });

    test('rejects an incorrect password', () async {
      final hash = await service.hashPassword('StrongPassword123!');

      final result = await service.verifyPassword(
        password: 'WrongPassword123!',
        encodedHash: hash,
      );

      expect(result, isFalse);
    });

    test('rejects an empty password during hashing', () async {
      await expectLater(service.hashPassword(''), throwsArgumentError);
    });

    test('rejects an excessively long password during hashing', () async {
      final password = 'a' * 1025;

      await expectLater(service.hashPassword(password), throwsArgumentError);
    });

    test('rejects an empty password during verification', () async {
      final result = await service.verifyPassword(
        password: '',
        encodedHash: 'invalid',
      );

      expect(result, isFalse);
    });

    test('rejects malformed encoded hashes', () async {
      final malformedHashes = [
        '',
        'invalid',
        'pbkdf2-sha256',
        'pbkdf2-sha256\$v=1\$i=100000\$salt',
        'unknown-algorithm\$v=1\$i=100000\$salt\$key',
        'pbkdf2-sha256\$v=2\$i=100000\$salt\$key',
        'pbkdf2-sha256\$v=1\$i=abc\$salt\$key',
        'pbkdf2-sha256\$v=1\$i=99999\$salt\$key',
        'pbkdf2-sha256\$v=1\$i=1000001\$salt\$key',
      ];

      for (final hash in malformedHashes) {
        final result = await service.verifyPassword(
          password: 'StrongPassword123!',
          encodedHash: hash,
        );

        expect(result, isFalse, reason: 'Should reject: $hash');
      }
    });

    test('rejects incorrect salt and derived-key lengths', () async {
      const password = 'StrongPassword123!';

      final invalidSaltHash =
          'pbkdf2-sha256\$v=1\$i=100000\$AQ\$'
          'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

      final invalidKeyHash =
          'pbkdf2-sha256\$v=1\$i=100000\$'
          'AAAAAAAAAAAAAAAAAAAAAA\$AQ';

      expect(
        await service.verifyPassword(
          password: password,
          encodedHash: invalidSaltHash,
        ),
        isFalse,
      );

      expect(
        await service.verifyPassword(
          password: password,
          encodedHash: invalidKeyHash,
        ),
        isFalse,
      );
    });

    test('rejects non-canonical Base64URL values', () async {
      const password = 'StrongPassword123!';

      final hash =
          'pbkdf2-sha256\$v=1\$i=100000\$'
          'AAAAAAAAAAAAAAAAAAAAAA=\$'
          'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

      final result = await service.verifyPassword(
        password: password,
        encodedHash: hash,
      );

      expect(result, isFalse);
    });

    test('rejects iteration counts outside constructor limits', () {
      expect(
        () => PasswordHashingService(iterations: 99999),
        throwsArgumentError,
      );

      expect(
        () => PasswordHashingService(iterations: 1000001),
        throwsArgumentError,
      );
    });

    test('uses production iteration count by default', () {
      final productionService = PasswordHashingService();

      expect(
        productionService.iterations,
        PasswordHashingService.defaultIterations,
      );
    });

    test('preserves whitespace and Unicode passwords', () async {
      const password = '  Pässwörd-پاکستان-123!  ';

      final hash = await service.hashPassword(password);

      expect(
        await service.verifyPassword(password: password, encodedHash: hash),
        isTrue,
      );

      expect(
        await service.verifyPassword(
          password: password.trim(),
          encodedHash: hash,
        ),
        isFalse,
      );
    });

    test('rejects passwords exceeding the verification length limit', () async {
      final result = await service.verifyPassword(
        password: 'a' * 1025,
        encodedHash: 'invalid',
      );

      expect(result, isFalse);
    });

    test('rejects oversized encoded hashes', () async {
      final result = await service.verifyPassword(
        password: 'StrongPassword123!',
        encodedHash: 'a' * 129,
      );

      expect(result, isFalse);
    });

    test('accepts the minimum permitted iteration count', () {
      expect(() => PasswordHashingService(iterations: 100000), returnsNormally);
    });

    test('PBKDF2 derives identical keys for identical inputs', () async {
      const password = 'StrongPassword123!';
      final salt = List<int>.filled(16, 42);

      final algorithm = Pbkdf2.hmacSha256(iterations: 100000, bits: 256);

      final first = await algorithm.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: salt,
      );

      final second = await algorithm.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: salt,
      );

      final firstSecret = SecretKeyData(await first.extractBytes());
      final secondSecret = SecretKeyData(await second.extractBytes());

      expect(firstSecret == secondSecret, isTrue);
    });
    test('generated hash can be decoded and independently verified', () async {
      const password = 'StrongPassword123!';

      final hash = await service.hashPassword(password);
      final parts = hash.split(r'$');

      final salt = base64Url.decode(base64Url.normalize(parts[3]));
      final expectedKey = base64Url.decode(base64Url.normalize(parts[4]));

      final algorithm = Pbkdf2.hmacSha256(iterations: 100000, bits: 256);

      final derivedKey = await algorithm.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: salt,
      );

      expect(await derivedKey.extractBytes(), expectedKey);
      expect(
        SecretKeyData(await derivedKey.extractBytes()) ==
            SecretKeyData(expectedKey),
        isTrue,
      );
    });
  });
}
