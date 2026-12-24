import '../platform/secure_secret_store.dart';
import 'e2ee_passphrase_policy.dart';

/// Reads and writes the E2EE passphrase in the OS-backed secret store (#35).
///
/// The passphrase is deliberately not part of `AppSettings` persistence: it
/// never enters `SharedPreferences`, a backup file or a cloud payload. This
/// class is the only writer, and [applyChange] refuses to store a new
/// passphrase unless the caller hands it the plan it built for that change,
/// so a stray `copyWith(e2eePassphrase: ...)` cannot orphan the cloud copy.
class E2eePassphraseService {
  const E2eePassphraseService(this.secrets);

  final SecureSecretStore secrets;

  /// The stored passphrase, or an empty string when there is none.
  ///
  /// A platform store that throws (a Windows profile without a credential
  /// store, a locked keystore) reads as "no passphrase": the app then asks for
  /// one instead of failing to start.
  Future<String> load() async {
    try {
      final value = await secrets.read(SecretKeys.e2eePassphrase);
      return value?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Writes [passphrase] and reads it back.
  ///
  /// A store that silently drops the value would otherwise look like a
  /// successful setup until the next launch asked for it again, so the write
  /// is only reported as done when the value comes back.
  Future<bool> saveVerified(String passphrase) async {
    final value = passphrase.trim();
    if (value.isEmpty) return false;
    try {
      await secrets.write(SecretKeys.e2eePassphrase, value);
      return (await secrets.read(SecretKeys.e2eePassphrase))?.trim() == value;
    } catch (_) {
      return false;
    }
  }

  Future<void> clear() async {
    try {
      await secrets.delete(SecretKeys.e2eePassphrase);
    } catch (_) {
      // Nothing to clean up if the store cannot be reached.
    }
  }

  /// Stores the passphrase for a change that was checked first.
  ///
  /// The caller hands in the plan it built for this change, so a stray
  /// `copyWith(e2eePassphrase: ...)` cannot write a new passphrase past the
  /// policy: only an allowed plan of kind [E2eePassphrasePlanKind.change]
  /// reaches the store.
  Future<bool> applyChange({
    required E2eePassphrasePlan plan,
    required String newPassphrase,
  }) async {
    if (!plan.allowed) return false;
    if (plan.kind != E2eePassphrasePlanKind.change) return false;
    return saveVerified(newPassphrase);
  }
}
