import 'dart:convert';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/security_service.dart';

void main() {
  group('encryptText / decryptText', () {
    test('round trip with the new format', () {
      final cipher = SecurityService.encryptText('يوم سعيد', 'secret');
      expect(cipher.startsWith('ENC2::'), isTrue);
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
}
