import 'dart:convert';

import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/security_service.dart';

void main() {
  group('encryptText / decryptText', () {
    test('round trip with the new format', () {
      final cipher = SecurityService.encryptText('يوم سعيد', 'secret');
      expect(cipher.startsWith('ENC3::'), isTrue);
      expect(SecurityService.decryptText(cipher, 'secret'), 'يوم سعيد');
    });

    test('same text gives different cipher text each time', () {
      final a = SecurityService.encryptText('hello', 'secret');
      final b = SecurityService.encryptText('hello', 'secret');
      expect(a, isNot(b));
      expect(SecurityService.decryptText(a, 'secret'), 'hello');
      expect(SecurityService.decryptText(b, 'secret'), 'hello');
    });

    test('wrong passphrase gives the locked message', () {
      final cipher = SecurityService.encryptText('hello', 'secret');
      expect(
        SecurityService.decryptText(cipher, 'wrong'),
        '🔒 [نص مشفّر — تأكد من كلمة مرور التشفير]',
      );
    });

    test('plain text is returned unchanged', () {
      expect(SecurityService.decryptText('عادي', 'secret'), 'عادي');
    });

    test('empty passphrase leaves the text as is', () {
      expect(SecurityService.encryptText('نص', '   '), 'نص');
    });

    test('legacy ENC:: texts still decrypt', () {
      final key = enc.Key(
        utf8.encode('secret'.padRight(32, '#').substring(0, 32)),
      );
      final legacy = 'ENC::${enc.Encrypter(enc.AES(key)).encrypt('قديم', iv: enc.IV.allZerosOfLength(16)).base64}';
      expect(SecurityService.decryptText(legacy, 'secret'), 'قديم');
    });

    test('v2 texts still decrypt', () {
      // Written by the pre-#57 code: PBKDF2-HMAC-SHA256('secret', fixed salt,
      // 8000 iterations) as a 32-byte AES key, AES-256-CBC with PKCS7 and a
      // fixed IV. A stored fixture rather than a live encrypt, so a change to
      // the v2 KDF or its format fails here instead of passing silently.
      const v2 = 'ENC2::ABEiM0RVZneImaq7zN3u/w==:/+7dzLuqmYh3ZlVEMyIRAA==:'
          'cXA+O0WcTvqle+LNvc3A4jRsKGJ5A4GzHA8ap6gtElWTlQfYnZsyLzuUBGErrNf6';
      expect(SecurityService.decryptText(v2, 'secret'), 'سجل قديم بالصيغة الثانية');
    });

    test('a v2 text that cannot be UTF-8 is rejected', () {
      // The plaintext behind this one is the raw bytes ff fe 80 81 42 c3 28,
      // which encryptText could never have written. v2 has no MAC, so this is
      // the only integrity check it has: a wrong passphrase that happens to
      // pass the padding check must not reach the UI as text.
      const v2 = 'ENC2::ABEiM0RVZneImaq7zN3u/w==:/+7dzLuqmYh3ZlVEMyIRAA==:'
          '7yGy0j3KVXlTgemAq7eAcw==';
      expect(
        SecurityService.decryptText(v2, 'secret'),
        '🔒 [نص مشفّر — تأكد من كلمة مرور التشفير]',
      );
    });
  });

  group('PIN hashing', () {
    test('validates 4 digit pins', () {
      expect(SecurityService.isValidPin('1234'), isTrue);
      expect(SecurityService.isValidPin('12a4'), isFalse);
      expect(SecurityService.isValidPin('12345'), isFalse);
      expect(SecurityService.isValidPin('123'), isFalse);
    });

    test('hash does not contain the PIN and verifies correctly', () {
      final hash = SecurityService.hashPin('4821');
      expect(hash.contains('4821'), isFalse);
      expect(SecurityService.verifyPin('4821', hash), isTrue);
      expect(SecurityService.verifyPin('0000', hash), isFalse);
    });

    test('same PIN gives different hashes because of the salt', () {
      expect(
        SecurityService.hashPin('1111'),
        isNot(SecurityService.hashPin('1111')),
      );
    });

    test('empty or broken stored hash never verifies', () {
      expect(SecurityService.verifyPin('1234', ''), isFalse);
      expect(SecurityService.verifyPin('1234', 'not-a-hash'), isFalse);
    });
  });

  v3Tests();
}

void v3Tests() {
  const locked = '🔒 [نص مشفّر — تأكد من كلمة مرور التشفير]';

  group('authenticated format', () {
    test('writes a v3 text with its iteration count in the header', () {
      final cipher = SecurityService.encryptText('hello', 'secret');
      expect(cipher.startsWith('ENC3::'), isTrue);
      final parts = cipher.substring('ENC3::'.length).split(':');
      expect(parts.length, 5);
      final iterations = int.parse(parts[0]);
      expect(iterations, greaterThanOrEqualTo(8000));
    });

    test('round trips and is randomised per text', () {
      final a = SecurityService.encryptText('hello', 'secret');
      final b = SecurityService.encryptText('hello', 'secret');
      expect(a, isNot(b));
      expect(SecurityService.decryptText(a, 'secret'), 'hello');
      expect(SecurityService.decryptText(b, 'secret'), 'hello');
    });

    test('an encrypted text is not encrypted again', () {
      final cipher = SecurityService.encryptText('hello', 'secret');
      expect(SecurityService.encryptText(cipher, 'secret'), cipher);
      expect(SecurityService.decryptText(cipher, 'secret'), 'hello');
    });

    test('a wrong passphrase never returns garbage', () {
      for (var i = 0; i < 200; i++) {
        final cipher = SecurityService.encryptText('hello world $i', 'secret');
        expect(
          SecurityService.decryptText(cipher, 'wrong'),
          locked,
          reason: 'iteration $i must be a rejection, not a guess',
        );
      }
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('tampering with any part is rejected', () {
      final cipher = SecurityService.encryptText('hello', 'secret');
      final body = cipher.substring('ENC3::'.length).split(':');
      String rebuild(String salt, String iv, String ct, String mac) =>
          'ENC3::${body[0]}:$salt:$iv:$ct:$mac';

      List<int> flip(String b64) {
        final bytes = base64.decode(b64);
        bytes[0] = bytes[0] ^ 0x01;
        return bytes;
      }

      final flippedCt = base64.encode(flip(body[3]));
      final flippedIv = base64.encode(flip(body[2]));
      final flippedSalt = base64.encode(flip(body[1]));
      final flippedMac = base64.encode(flip(body[4]));

      expect(
        SecurityService.decryptText(
          rebuild(body[1], body[2], flippedCt, body[4]),
          'secret',
        ),
        locked,
      );
      expect(
        SecurityService.decryptText(
          rebuild(body[1], flippedIv, body[3], body[4]),
          'secret',
        ),
        locked,
      );
      expect(
        SecurityService.decryptText(
          rebuild(flippedSalt, body[2], body[3], body[4]),
          'secret',
        ),
        locked,
      );
      expect(
        SecurityService.decryptText(
          rebuild(body[1], body[2], body[3], flippedMac),
          'secret',
        ),
        locked,
      );
    });

    test('an out-of-range iteration count is refused, not run', () {
      final cipher = SecurityService.encryptText('hello', 'secret');
      final body = cipher.substring('ENC3::'.length).split(':');
      for (final bad in ['0', '999999999', 'notanumber']) {
        final tampered = 'ENC3::$bad:${body[1]}:${body[2]}:${body[3]}:${body[4]}';
        expect(SecurityService.decryptText(tampered, 'secret'), locked);
      }
    });
  });
}
