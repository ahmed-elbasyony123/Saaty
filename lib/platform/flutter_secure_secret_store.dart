import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'secure_secret_store.dart';

/// Unified `flutter_secure_storage` adapter shared by Android and desktop
/// (Windows Credential Manager / DPAPI + AES-GCM).
class FlutterSecureSecretStore extends SecureSecretStore {
  FlutterSecureSecretStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}
