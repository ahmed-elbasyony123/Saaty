/// Canonical keys stored exclusively in [SecureSecretStore] (never synced to
/// cloud or written to plaintext backups).
abstract final class SecretKeys {
  static const String e2eePassphrase = 'saaty_e2ee_passphrase';
  static const String googleOAuthTokens = 'saaty_google_oauth_tokens';
  static const String notionToken = 'saaty_notion_token';
  static const String notionDatabaseId = 'saaty_notion_database_id';
  static const String notionTasksDatabaseId = 'saaty_notion_tasks_database_id';
  static const String localDbEncryptionKey = 'saaty_local_db_key_v1';
}

/// Seam 6: Secure OS-backed credential storage boundary.
///
/// Backed by `flutter_secure_storage` on both Android and Windows, with
/// [InMemorySecretStore] for pure-Dart unit tests.
abstract class SecureSecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<void> deleteAll();
}

/// Pure-Dart in-memory fake for unit tests.
class InMemorySecretStore extends SecureSecretStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    _values.clear();
  }

  Map<String, String> snapshot() => Map<String, String>.unmodifiable(_values);
}
