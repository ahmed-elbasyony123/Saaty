import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/sync_status.dart';
import 'package:saaty_journal/services/sync_trigger_policy.dart';

/// #35: the automatic sync triggers.
void main() {
  group('the refocus cooldown', () {
    test('a device that never synced syncs on its first focus', () {
      expect(
        SyncTriggerPolicy.shouldSyncOnFocus(
          nowMs: 1000,
          lastAttemptAtMs: 0,
        ),
        isTrue,
      );
    });

    test('a refocus inside two minutes is skipped', () {
      const now = 1000000;
      expect(
        SyncTriggerPolicy.shouldSyncOnFocus(
          nowMs: now,
          lastAttemptAtMs: now - 60000,
        ),
        isFalse,
      );
      expect(
        SyncTriggerPolicy.shouldSyncOnFocus(
          nowMs: now,
          lastAttemptAtMs: now - SyncTriggerPolicy.focusCooldownMs + 1,
        ),
        isFalse,
      );
    });

    test('a refocus at or after two minutes syncs', () {
      const now = 1000000;
      expect(
        SyncTriggerPolicy.shouldSyncOnFocus(
          nowMs: now,
          lastAttemptAtMs: now - SyncTriggerPolicy.focusCooldownMs,
        ),
        isTrue,
      );
    });
  });

  group('the error backoff', () {
    test('no failures means the plain poll interval', () {
      expect(SyncTriggerPolicy.backoffMs(0), SyncTriggerPolicy.idlePollMs);
    });

    test('one failure doubles the interval and two reach the ceiling', () {
      expect(SyncTriggerPolicy.backoffMs(1), SyncTriggerPolicy.idlePollMs * 2);
      expect(SyncTriggerPolicy.backoffMs(2), SyncTriggerPolicy.maxBackoffMs);
      expect(SyncTriggerPolicy.backoffMs(50), SyncTriggerPolicy.maxBackoffMs);
    });

    test('a failure inside its window holds the next attempt back', () {
      const now = 5000000;
      expect(
        SyncTriggerPolicy.isBackingOff(
          nowMs: now,
          lastAttemptAtMs: now - 60000,
          consecutiveFailures: 1,
        ),
        isTrue,
      );
      expect(
        SyncTriggerPolicy.isBackingOff(
          nowMs: now,
          lastAttemptAtMs: now - SyncTriggerPolicy.maxBackoffMs - 1,
          consecutiveFailures: 3,
        ),
        isFalse,
      );
    });

    test('no failures means no backoff', () {
      expect(
        SyncTriggerPolicy.isBackingOff(
          nowMs: 5000000,
          lastAttemptAtMs: 4999999,
          consecutiveFailures: 0,
        ),
        isFalse,
      );
    });
  });

  group('the idle poll', () {
    test('pauses while the passphrase is missing', () {
      expect(
        SyncTriggerPolicy.idlePollAllowed(SyncStatus.needsPassphrase),
        isFalse,
      );
    });

    test('runs in every other state, including after a failure', () {
      expect(SyncTriggerPolicy.idlePollAllowed(SyncStatus.idle), isTrue);
      expect(SyncTriggerPolicy.idlePollAllowed(SyncStatus.ok), isTrue);
      expect(SyncTriggerPolicy.idlePollAllowed(SyncStatus.error), isTrue);
      expect(SyncTriggerPolicy.idlePollAllowed(SyncStatus.syncing), isTrue);
    });
  });
}
