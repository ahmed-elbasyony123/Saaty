import 'dart:convert';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:local_auth/local_auth.dart';

class SecurityService {
  static final LocalAuthentication _auth = LocalAuthentication();
  static const _encPrefix = 'ENC::';

  static Future<bool> authenticateWithBiometrics() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      if (!canCheck && !isSupported) return false;
      return await _auth.authenticate(
        localizedReason: 'افتح تطبيق ساعتي باستخدام البصمة أو الوجه',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }

  static enc.Key _deriveKey(String passphrase) {
    final padded = passphrase.padRight(32, '#').substring(0, 32);
    return enc.Key(utf8.encode(padded));
  }

  static String encryptText(String plainText, String passphrase) {
    if (passphrase.trim().isEmpty || plainText.startsWith(_encPrefix)) {
      return plainText;
    }
    try {
      final key = _deriveKey(passphrase.trim());
      final iv = enc.IV.fromLength(16);
      final encrypter = enc.Encrypter(enc.AES(key));
      final encrypted = encrypter.encrypt(plainText, iv: iv);
      return '$_encPrefix${encrypted.base64}';
    } catch (_) {
      return plainText;
    }
  }

  static String decryptText(String cipherOrPlain, String passphrase) {
    if (!cipherOrPlain.startsWith(_encPrefix) || passphrase.trim().isEmpty) {
      return cipherOrPlain;
    }
    try {
      final key = _deriveKey(passphrase.trim());
      final iv = enc.IV.fromLength(16);
      final encrypter = enc.Encrypter(enc.AES(key));
      final b64 = cipherOrPlain.substring(_encPrefix.length);
      return encrypter.decrypt64(b64, iv: iv);
    } catch (_) {
      return '🔒 [نص مشفّر — تأكد من كلمة مرور التشفير]';
    }
  }
}
