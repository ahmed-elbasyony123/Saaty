/// The cloud-sync state the UI shows (#35).
///
/// One enum, set by `SyncCoordinator` and read by the shell banner and the
/// settings card, so no widget derives a status of its own from a message
/// string.
enum SyncStatus {
  /// No sync has run in this session yet.
  idle,

  /// A round-trip is in flight.
  syncing,

  /// The last round-trip finished and nothing is left to do.
  ok,

  /// The cloud holds rows this device cannot open. Uploads of the encrypted
  /// tables stay paused until the passphrase is entered.
  needsPassphrase,

  /// The last round-trip failed: offline, a rejected key, a missing table.
  error,
}
