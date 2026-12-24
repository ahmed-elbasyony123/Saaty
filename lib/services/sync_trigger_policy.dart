import 'sync_status.dart';

/// When the automatic sync triggers may fire (#35).
///
/// Pure, so the cadence can be tested without timers: the coordinator asks
/// this class and only then arms a timer or starts a round-trip.
class SyncTriggerPolicy {
  const SyncTriggerPolicy._();

  /// A window refocus or an app resume only syncs when the last attempt is at
  /// least this old. Alt-tabbing between two windows must not turn into one
  /// request per switch.
  static const int focusCooldownMs = 2 * 60 * 1000;

  /// The tray-idle poll: a machine left running keeps pulling changes.
  static const int idlePollMs = 15 * 60 * 1000;

  /// Ceiling of the error backoff. Long enough to stop hammering a broken
  /// project, short enough that a laptop that was offline overnight recovers
  /// within the hour.
  static const int maxBackoffMs = 60 * 60 * 1000;

  /// Whether a refocus is allowed to sync.
  ///
  /// A device that has never attempted a sync is always allowed: there is no
  /// recent attempt to coalesce with.
  static bool shouldSyncOnFocus({
    required int nowMs,
    required int lastAttemptAtMs,
  }) {
    if (lastAttemptAtMs <= 0) return true;
    return nowMs - lastAttemptAtMs >= focusCooldownMs;
  }

  /// The wait after [consecutiveFailures] failed round-trips: the poll
  /// interval doubled per failure, capped at [maxBackoffMs]. One failure
  /// waits 30 minutes, two or more wait the hour.
  static int backoffMs(int consecutiveFailures) {
    if (consecutiveFailures <= 0) return idlePollMs;
    final doublings = consecutiveFailures > 2 ? 2 : consecutiveFailures;
    final ms = idlePollMs * (1 << doublings);
    return ms > maxBackoffMs ? maxBackoffMs : ms;
  }

  /// Whether a failure is still inside its backoff window.
  static bool isBackingOff({
    required int nowMs,
    required int lastAttemptAtMs,
    required int consecutiveFailures,
  }) {
    if (consecutiveFailures <= 0) return false;
    if (lastAttemptAtMs <= 0) return false;
    return nowMs - lastAttemptAtMs < backoffMs(consecutiveFailures);
  }

  /// The idle poll does not run while the passphrase is missing: every
  /// round-trip would pull the same unreadable rows and push nothing, and the
  /// user already has the banner telling them what to do.
  static bool idlePollAllowed(SyncStatus status) =>
      status != SyncStatus.needsPassphrase;
}
