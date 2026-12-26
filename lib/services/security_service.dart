import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart' as crypto;
import 'package:encrypt/encrypt.dart' as enc;
import 'package:local_auth/local_auth.dart';
import '../platform/platform.dart';
import 'app_log.dart';

/// Thrown when a text that must be encrypted cannot be.
///
/// Before #35 the encryption helpers returned the plaintext on any failure, so
/// a broken encryptor silently stored and synced the user's words in the clear
/// with nothing but a log line. The default is now the other way round: the
/// caller finds out, and a row that could not be encrypted is neither stored
/// nor uploaded.
class E2eeEncryptionException implements Exception {
  const E2eeEncryptionException(this.cause);

  final String cause;

  @override
  String toString() => 'E2eeEncryptionException: $cause';
}

class SecurityService {
  static final LocalAuthentication _auth = LocalAuthentication();

  // Old format from v7.x: fixed IV and a padded passphrase key. Read-only now.
  static const _legacyPrefix = 'ENC::';
  // New format: random salt + random IV per text, key from PBKDF2.
  static const _v2Prefix = 'ENC2::';
  // Authenticated format: the iteration count travels with the text.
  static const _v3Prefix = 'ENC3::';
  // Never below the v2 count (8000); stored per text so raising it later
  // does not need another format.
  static const _v3Iterations = 20000;
  static const _v3MinIterations = 1000;
  static const _v3MaxIterations = 1000000;
  static const failedDecryptMessage = '🔒 [نص مشفّر — تأكد من كلمة مرور التشفير]';

  static const _pinScheme = 'pbkdf2-sha256';
  static const _pinIterations = 12000;
  static const _encryptIterations = 8000;

  static Future<bool> authenticateWithBiometrics() async {
    if (!AppDependencies.current.capabilities.supportsBiometrics) return false;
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
    } catch (e, st) {
      logError('biometrics', e, st);
      return false;
    }
  }

  // ---------- PIN hashing ----------

  static bool isValidPin(String pin) => RegExp(r'^\d{4}$').hasMatch(pin.trim());

  /// Returns a salted PBKDF2 hash string. The PIN itself is never stored.
  static String hashPin(String pin) {
    final salt = _randomBytes(16);
    final hash = _pbkdf2(
      password: pin.trim(),
      salt: salt,
      iterations: _pinIterations,
    );
    return '$_pinScheme\$$_pinIterations\$${base64.encode(salt)}\$${base64.encode(hash)}';
  }

  static bool verifyPin(String pin, String stored) {
    try {
      final parts = stored.split(r'$');
      if (parts.length != 4 || parts[0] != _pinScheme) return false;
      final iterations = int.tryParse(parts[1]) ?? 0;
      if (iterations <= 0) return false;
      final salt = base64.decode(parts[2]);
      final expected = base64.decode(parts[3]);
      final actual = _pbkdf2(
        password: pin.trim(),
        salt: salt,
        iterations: iterations,
        length: expected.length,
      );
      if (actual.length != expected.length) return false;
      var diff = 0;
      for (var i = 0; i < actual.length; i++) {
        diff |= actual[i] ^ expected[i];
      }
      return diff == 0;
    } catch (e, st) {
      logError('verifyPin', e, st);
      return false;
    }
  }

  // ---------- Text encryption (E2EE) ----------

  static String encryptText(String plainText, String passphrase) {
    final pass = passphrase.trim();
    // A text that already carries a format prefix is ciphertext. Encrypting it
    // again would store something that needs two passes to read, so every
    // prefix the app has written is passed through, v3 included.
    if (pass.isEmpty ||
        plainText.startsWith(_v3Prefix) ||
        plainText.startsWith(_v2Prefix) ||
        plainText.startsWith(_legacyPrefix)) {
      return plainText;
    }
    try {
      final salt = _randomBytes(16);
      final iv = _randomBytes(16);
      final keys = _deriveKeys(pass, salt, _v3Iterations);
      final encrypter = enc.Encrypter(
        enc.AES(enc.Key(keys.encKey), mode: enc.AESMode.cbc, padding: 'PKCS7'),
      );
      final encrypted = encrypter.encrypt(plainText, iv: enc.IV(iv));
      final cipherBytes = encrypted.bytes;
      final tag = _mac(keys.macKey, _v3Iterations, salt, iv, cipherBytes);
      return '$_v3Prefix$_v3Iterations:${base64.encode(salt)}:'
          '${base64.encode(iv)}:${base64.encode(cipherBytes)}:'
          '${base64.encode(tag)}';
    } catch (e, st) {
      logError('encrypt', e, st);
      // Fail closed. Returning [plainText] here is what let an entry be stored
      // and synced unencrypted while the UI said it was encrypted.
      throw E2eeEncryptionException('$e');
    }
  }

  /// [encryptText] for callers that must not throw.
  ///
  /// Returns null when the text could not be encrypted: the caller then has to
  /// drop the row rather than store it in the clear.
  static String? tryEncryptText(String plainText, String passphrase) {
    try {
      return encryptText(plainText, passphrase);
    } on E2eeEncryptionException {
      return null;
    }
  }

  static String decryptText(String cipherOrPlain, String passphrase) {
    final pass = passphrase.trim();
    if (pass.isEmpty) return cipherOrPlain;

    if (cipherOrPlain.startsWith(_v3Prefix)) {
      try {
        final parts = cipherOrPlain.substring(_v3Prefix.length).split(':');
        if (parts.length != 5) return failedDecryptMessage;
        final iterations = int.tryParse(parts[0]);
        if (iterations == null ||
            iterations < _v3MinIterations ||
            iterations > _v3MaxIterations) {
          return failedDecryptMessage;
        }
        final salt = base64.decode(parts[1]);
        final iv = base64.decode(parts[2]);
        if (salt.length != 16 || iv.length != 16) return failedDecryptMessage;
        final cipherBytes = base64.decode(parts[3]);
        final tag = base64.decode(parts[4]);
        final keys = _deriveKeys(pass, salt, iterations);
        if (!_constantTimeEquals(
          _mac(keys.macKey, iterations, salt, iv, cipherBytes),
          tag,
        )) {
          // A wrong passphrase and a tampered text are indistinguishable here
          // by design: both are a rejection, never a guess.
          return failedDecryptMessage;
        }
        final encrypter = enc.Encrypter(
          enc.AES(enc.Key(keys.encKey), mode: enc.AESMode.cbc, padding: 'PKCS7'),
        );
        return encrypter.decrypt(
          enc.Encrypted(Uint8List.fromList(cipherBytes)),
          iv: enc.IV(iv),
        );
      } catch (e, st) {
        logError('decrypt', e, st);
        return failedDecryptMessage;
      }
    }

    if (cipherOrPlain.startsWith(_v2Prefix)) {
      try {
        final parts = cipherOrPlain.substring(_v2Prefix.length).split(':');
        if (parts.length != 3) return failedDecryptMessage;
        final salt = base64.decode(parts[0]);
        final iv = base64.decode(parts[1]);
        if (salt.length != 16 || iv.length != 16) return failedDecryptMessage;
        final keyBytes = _pbkdf2(
          password: pass,
          salt: salt,
          iterations: _encryptIterations,
        );
        final encrypter = enc.Encrypter(
          enc.AES(enc.Key(keyBytes), mode: enc.AESMode.cbc, padding: null),
        );
        final bytes = encrypter.decryptBytes(
          enc.Encrypted(base64.decode(parts[2])),
          iv: enc.IV(iv),
        );
        final unpadded = _stripPkcs7(bytes);
        if (unpadded == null) return failedDecryptMessage;
        try {
          return utf8.decode(unpadded);
        } on FormatException {
          // v2 carries no MAC, so a wrong passphrase can still pass the padding
          // check. A text that is not valid UTF-8 was never written by
          // encryptText, so it is a rejection rather than a guess.
          return failedDecryptMessage;
        }
      } catch (e, st) {
        logError('decrypt', e, st);
        return failedDecryptMessage;
      }
    }

    if (cipherOrPlain.startsWith(_legacyPrefix)) {
      // Backward compatibility for texts encrypted by older versions.
      final b64 = cipherOrPlain.substring(_legacyPrefix.length);
      final key = _legacyKey(pass);
      // Legacy format used a fixed all-zero IV.
      // (IV.fromLength creates random bytes in the encrypt package.)
      final iv = enc.IV.allZerosOfLength(16);
      // Older versions used the default SIC mode with PKCS7 padding.
      // Some encrypt + pointycastle versions fail to unpad SIC output, so
      // decrypt without padding and strip the pad bytes by hand.
      try {
        final unpadEncrypter =
            enc.Encrypter(enc.AES(key, padding: null));
        final bytes = unpadEncrypter.decryptBytes(
          enc.Encrypted(base64.decode(b64)),
          iv: iv,
        );
        final unpadded = _stripPkcs7(bytes);
        if (unpadded != null) return utf8.decode(unpadded);
      } catch (e, st) {
        logError('decrypt-legacy-nopad', e, st);
      }
      // Fallback: plain default decrypt for formats that need the library pad.
      try {
        final encrypter = enc.Encrypter(enc.AES(key));
        return encrypter.decrypt64(b64, iv: iv);
      } catch (e, st) {
        logError('decrypt-legacy', e, st);
        return failedDecryptMessage;
      }
    }

    return cipherOrPlain;
  }

  // ---------- Helpers ----------

  /// Removes PKCS7 padding bytes. Returns null when the pad is invalid.
  static List<int>? _stripPkcs7(List<int> data) {
    if (data.isEmpty) return null;
    final pad = data.last;
    if (pad < 1 || pad > 16 || pad > data.length) return null;
    for (var i = data.length - pad; i < data.length; i++) {
      if (data[i] != pad) return null;
    }
    return data.sublist(0, data.length - pad);
  }

  static enc.Key _legacyKey(String passphrase) {
    final padded = passphrase.padRight(32, '#').substring(0, 32);
    return enc.Key(utf8.encode(padded));
  }

  /// PBKDF2-HMAC-SHA256, implemented with the small `crypto` package.
  /// One PBKDF2 pass, split into an encryption key and a separate MAC key.
  static ({Uint8List encKey, Uint8List macKey}) _deriveKeys(
    String password,
    List<int> salt,
    int iterations,
  ) {
    final both = _pbkdf2(
      password: password,
      salt: salt,
      iterations: iterations,
      length: 64,
    );
    return (
      encKey: Uint8List.sublistView(both, 0, 32),
      macKey: Uint8List.sublistView(both, 32, 64),
    );
  }

  /// HMAC-SHA256 over the format tag and the raw salt, IV and ciphertext.
  static Uint8List _mac(
    Uint8List macKey,
    int iterations,
    List<int> salt,
    List<int> iv,
    List<int> cipherBytes,
  ) {
    final input = <int>[
      ...utf8.encode('ENC3'),
      ...utf8.encode(iterations.toString()),
      ...salt,
      ...iv,
      ...cipherBytes,
    ];
    return Uint8List.fromList(crypto.Hmac(crypto.sha256, macKey).convert(input).bytes);
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static Uint8List _pbkdf2({
    required String password,
    required List<int> salt,
    required int iterations,
    int length = 32,
  }) {
    final hmac = crypto.Hmac(crypto.sha256, utf8.encode(password));
    final out = <int>[];
    var block = 1;
    while (out.length < length) {
      final blockIndex = [
        (block >> 24) & 0xff,
        (block >> 16) & 0xff,
        (block >> 8) & 0xff,
        block & 0xff,
      ];
      var u = hmac.convert([...salt, ...blockIndex]).bytes;
      final t = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      out.addAll(t);
      block++;
    }
    return Uint8List.fromList(out.sublist(0, length));
  }

  static Uint8List _randomBytes(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(length, (_) => rng.nextInt(256)));
  }
}
