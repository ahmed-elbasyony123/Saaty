import '../models/app_models.dart';
import 'cloud_sync_service.dart';

/// The answer to "does this passphrase open what the account already holds?".
class PassphraseProbeResult {
  const PassphraseProbeResult({
    required this.ok,
    required this.message,
    required this.anyEncryptedRows,
    required this.sampleVerified,
  });

  /// False when the probe could not run at all (offline, signed out, missing
  /// table). [message] then says why, and nothing is decided on the strength
  /// of a probe that did not happen.
  final bool ok;
  final String message;

  /// Whether the account holds any encrypted row.
  final bool anyEncryptedRows;

  /// Whether the candidate passphrase opened the sampled row.
  final bool sampleVerified;
}

/// The seam for the remote passphrase check, so `SyncCoordinator` can be
/// driven in tests without a network.
typedef PassphraseProbe = Future<PassphraseProbeResult> Function(
  String passphrase,
  AppSettings settings,
);

/// Production probe: reads the account's encrypted rows and tries a sample.
Future<PassphraseProbeResult> remotePassphraseProbe(
  String passphrase,
  AppSettings settings,
) async {
  final scan = await CloudSyncService.scanRemoteEncryption(
    settings: settings,
    passphrase: passphrase,
  );
  return PassphraseProbeResult(
    ok: scan.ok,
    message: scan.message,
    anyEncryptedRows: scan.anyEncryptedRows,
    sampleVerified: scan.sampleVerified,
  );
}
