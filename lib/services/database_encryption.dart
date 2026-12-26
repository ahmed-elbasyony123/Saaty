import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart' show Database, OnDatabaseCreateFn, OnDatabaseVersionChangeFn;
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;

import '../platform/secure_secret_store.dart';
import 'app_log.dart';

/// Standard 16-byte ASCII header present at byte 0 of every unencrypted SQLite 3 file.
const List<int> kSqlitePlaintextMagic = <int>[
  0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, 0x66,
  0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0x00,
];

/// Returns true iff [header] starts with the unencrypted SQLite 3 magic bytes.
bool isPlaintextSqliteHeader(List<int> header) {
  if (header.length < kSqlitePlaintextMagic.length) return false;
  for (var i = 0; i < kSqlitePlaintextMagic.length; i++) {
    if (header[i] != kSqlitePlaintextMagic[i]) return false;
  }
  return true;
}

/// Reads the first 16 bytes of [file] to check whether it is unencrypted SQLite.
Future<bool> isPlaintextSqliteFile(File file) async {
  if (!await file.exists()) return false;
  final raf = await file.open();
  try {
    final header = await raf.read(kSqlitePlaintextMagic.length);
    return isPlaintextSqliteHeader(header);
  } finally {
    await raf.close();
  }
}

/// Escapes single quotes for SQLite string literals used in PRAGMA/ATTACH statements.
String escapeSqlLiteral(String value) => value.replaceAll("'", "''");

/// Generates a cryptographically random 256-bit key encoded as base64url.
String generateDatabaseEncryptionKey() {
  final rnd = Random.secure();
  final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

/// Reads the persisted database key from [secrets], generating and saving a
/// fresh 256-bit key when [allowCreate] is true and none exists yet.
Future<String> resolveOrCreateDatabaseKey(
  SecureSecretStore secrets, {
  required bool allowCreate,
}) async {
  final existing = await secrets.read(SecretKeys.localDbEncryptionKey);
  if (existing != null && existing.trim().isNotEmpty) {
    return existing.trim();
  }
  if (!allowCreate) {
    throw StateError(
      'Encrypted local database exists but its encryption key is missing from secure storage.',
    );
  }
  final generated = generateDatabaseEncryptionKey();
  await secrets.write(SecretKeys.localDbEncryptionKey, generated);
  return generated;
}

Future<void> _deleteIfExists(File file) async {
  try {
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
}

Future<void> _removeSidecars(String dbPath) async {
  for (final suffix in const ['-wal', '-shm', '-journal']) {
    await _deleteIfExists(File('$dbPath$suffix'));
  }
}

/// Attempts a safe, atomic in-place migration of an existing unencrypted SQLite
/// file to SQLCipher AES-256. Returns `true` when [dbPath] is now encrypted.
Future<bool> _migratePlaintextToSqlCipher(String dbPath, String key) async {
  final tempPath = '$dbPath.enc_tmp';
  final tempFile = File(tempPath);
  await _deleteIfExists(tempFile);
  await _removeSidecars(tempPath);

  Database? plainDb;
  Database? verifyDb;
  try {
    plainDb = await sqlcipher.openDatabase(
      dbPath,
      password: '',
      singleInstance: false,
    );
    final versionRows = await plainDb.rawQuery('PRAGMA user_version;');
    final userVersion = versionRows.isNotEmpty
        ? (versionRows.first.values.first as num?)?.toInt() ?? 0
        : 0;

    final escapedTemp = escapeSqlLiteral(tempPath);
    final escapedKey = escapeSqlLiteral(key);
    await plainDb.execute(
      "ATTACH DATABASE '$escapedTemp' AS encrypted KEY '$escapedKey';",
    );
    await plainDb.rawQuery("SELECT sqlcipher_export('encrypted');");
    await plainDb.execute('DETACH DATABASE encrypted;');
    await plainDb.close();
    plainDb = null;

    // Preserve user_version and verify the encrypted copy opens cleanly.
    verifyDb = await sqlcipher.openDatabase(
      tempPath,
      password: key,
      singleInstance: false,
    );
    if (userVersion > 0) {
      await verifyDb.execute('PRAGMA user_version = $userVersion;');
    }
    await verifyDb.rawQuery('SELECT count(*) FROM sqlite_master;');
    await verifyDb.close();
    verifyDb = null;

    if (await isPlaintextSqliteFile(tempFile)) {
      throw StateError('Migrated database still has plaintext SQLite header.');
    }

    await _removeSidecars(dbPath);
    final original = File(dbPath);
    final backupPath = '$dbPath.plain_bak';
    final backupFile = File(backupPath);
    await _deleteIfExists(backupFile);

    await original.rename(backupPath);
    try {
      await tempFile.rename(dbPath);
    } catch (_) {
      // Restore original plaintext DB immediately if final rename fails.
      if (await backupFile.exists() && !await original.exists()) {
        await backupFile.rename(dbPath);
      }
      rethrow;
    }
    await _deleteIfExists(backupFile);
    await _removeSidecars(tempPath);
    return true;
  } catch (e, st) {
    logError('sqlcipherMigrate', e, st);
    try {
      await plainDb?.close();
    } catch (_) {}
    try {
      await verifyDb?.close();
    } catch (_) {}
    await _deleteIfExists(tempFile);
    await _removeSidecars(tempPath);
    return false;
  }
}

/// Opens [fullPath] using SQLCipher AES-256 on Android.
///
/// - Fresh install: generates a 256-bit key in [secrets] and opens encrypted.
/// - Existing plaintext DB (pre-v1.8.7): migrates atomically via
///   `sqlcipher_export`; on migration failure, leaves plaintext intact so user
///   data is never lost.
/// - Existing encrypted DB: requires its stored key and opens encrypted.
Future<Database> openEncryptedAndroidDatabase({
  required String fullPath,
  required int version,
  required SecureSecretStore secrets,
  OnDatabaseCreateFn? onCreate,
  OnDatabaseVersionChangeFn? onUpgrade,
}) async {
  final dbFile = File(fullPath);
  final exists = await dbFile.exists();
  final isPlaintext = exists && await isPlaintextSqliteFile(dbFile);

  if (exists && !isPlaintext) {
    final key = await resolveOrCreateDatabaseKey(secrets, allowCreate: false);
    return sqlcipher.openDatabase(
      fullPath,
      password: key,
      version: version,
      onCreate: onCreate,
      onUpgrade: onUpgrade,
    );
  }

  final key = await resolveOrCreateDatabaseKey(secrets, allowCreate: true);
  if (isPlaintext) {
    final migrated = await _migratePlaintextToSqlCipher(fullPath, key);
    if (!migrated) {
      // Keep the untouched plaintext DB readable rather than crashing or losing data.
      return sqlcipher.openDatabase(
        fullPath,
        password: '',
        version: version,
        onCreate: onCreate,
        onUpgrade: onUpgrade,
      );
    }
  }

  return sqlcipher.openDatabase(
    fullPath,
    password: key,
    version: version,
    onCreate: onCreate,
    onUpgrade: onUpgrade,
  );
}
