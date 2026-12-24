import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/platform/sync_stamp_store.dart';
import 'package:saaty_journal/services/guest_merge_policy.dart';
import 'package:saaty_journal/services/passphrase_probe.dart';
import 'package:saaty_journal/services/sync_status.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/sync_coordinator.dart';
import 'package:saaty_journal/state/session_hooks.dart';

/// #35: the sync experience end to end, without a network.
void main() {
  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late InMemorySecretStore secrets;
  late InMemorySyncStampStore stamps;
  late AppSessionState state;
  late List<String> snacks;
  late _FakeCloudSyncGateway gateway;
  late PassphraseProbe probe;
  late PassphraseProbeResult probeResult;

  setUp(() {
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    secrets = InMemorySecretStore();
    stamps = InMemorySyncStampStore();
    state = AppSessionState();
    snacks = [];
    gateway = _FakeCloudSyncGateway();
    probeResult = const PassphraseProbeResult(
      ok: true,
      message: '',
      anyEncryptedRows: false,
      sampleVerified: false,
    );
    probe = (passphrase, settings) async => probeResult;
  });

  SyncCoordinator build() {
    final hooks = SessionHooks(
      onChanged: () {},
      refreshWidgets: () async {},
      showSnack: snacks.add,
      showSnackBar: (_) {},
      scheduleCloudSync: () {},
      syncStreakRiskReminder: () async {},
      navigatorContext: () => null,
      updateSettings: (updated) async {
        state.settings = updated;
        await settingsStore.saveSettings(updated);
      },
      rescheduleReminders: () async {},
    );
    return SyncCoordinator(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
        cloudSync: gateway,
        secrets: secrets,
      ),
      state: state,
      hooks: hooks,
      stampStore: stamps,
      passphraseProbe: probe,
    );
  }

  Future<void> addEntry(String id, {required int updatedAt}) => data.upsertEntry(
        JournalEntry(
          id: id,
          date: '2026-12-24',
          hour: 9,
          text: 'سجل',
          category: 'عمل',
          updatedAt: updatedAt,
        ),
      );

  group('sync status', () {
    test('a round-trip that could not open the ciphertext needs a passphrase',
        () async {
      gateway.needsPassphrase = true;
      final sync = build();

      await sync.runAutoCloudSync();

      expect(state.syncStatus, SyncStatus.needsPassphrase);
      expect(state.lastSyncMessage, 'sync_ok');
      expect(state.consecutiveSyncFailures, 0);
    });

    test('a clean round-trip is ok', () async {
      final sync = build();

      await sync.runAutoCloudSync();

      expect(state.syncStatus, SyncStatus.ok);
    });

    test('a failed round-trip is an error and counts', () async {
      gateway
        ..ok = false
        ..message = 'offline';
      final sync = build();

      await sync.runAutoCloudSync();

      expect(state.syncStatus, SyncStatus.error);
      expect(state.consecutiveSyncFailures, 1);
    });

    test('dismissing the banner holds for the same condition', () async {
      gateway.needsPassphrase = true;
      final sync = build();
      await sync.runAutoCloudSync();
      sync.dismissPassphraseBanner();

      await sync.runAutoCloudSync();

      expect(state.passphraseBannerDismissed, isTrue);
    });

    test('a new condition re-opens a dismissed banner', () async {
      gateway.needsPassphrase = true;
      final sync = build();
      await sync.runAutoCloudSync();
      sync.dismissPassphraseBanner();

      gateway.needsPassphrase = false;
      await sync.runAutoCloudSync();
      gateway.needsPassphrase = true;
      await sync.runAutoCloudSync();

      expect(state.passphraseBannerDismissed, isFalse);
    });
  });

  group('the idle poll', () {
    test('does nothing while the passphrase is missing', () async {
      state.syncStatus = SyncStatus.needsPassphrase;
      final sync = build();

      await sync.runIdlePoll();

      expect(gateway.syncCalls, 0);
    });

    test('backs off after a failure', () async {
      gateway
        ..ok = false
        ..message = 'offline';
      final sync = build();
      await sync.runAutoCloudSync();

      await sync.runIdlePoll();

      expect(gateway.syncCalls, 1);
    });

    test('runs when the status is clear', () async {
      final sync = build();

      await sync.runIdlePoll();

      expect(gateway.syncCalls, 1);
    });
  });

  group('sign-in', () {
    test('a guest keeps its rows and they go up with the account', () async {
      state.settings = AppSettings(syncUserId: 'u_guest', lastCloudSyncAt: 0);
      await addEntry('mine', updatedAt: 100);
      final sync = build();

      await sync.handleClerkUserChanged('user_2abc');

      expect(state.settings.syncUserId, 'user_2abc');
      expect(gateway.syncCalls, 1);
      expect(await data.getAllEntries(), hasLength(1));
    });

    test('another account with unsynced rows uploads nothing', () async {
      state.settings = AppSettings(syncUserId: 'user_first', lastCloudSyncAt: 10);
      await addEntry('theirs', updatedAt: 500);
      final sync = build();

      await sync.handleClerkUserChanged('user_second');

      expect(gateway.syncCalls, 0);
      expect(state.settings.syncUserId, 'user_first');
      expect(await data.getAllEntries(), hasLength(1));
      expect(state.syncStatus, SyncStatus.error);
      expect(snacks.single, contains('حساب تاني'));
    });

    test('another account whose rows are synced clears them first', () async {
      state.settings = AppSettings(syncUserId: 'user_first', lastCloudSyncAt: 900);
      await addEntry('theirs', updatedAt: 500);
      final sync = build();

      await sync.handleClerkUserChanged('user_second');

      expect(await data.getAllEntries(), isEmpty);
      expect(state.settings.syncUserId, 'user_second');
      expect(gateway.syncCalls, 1);
      expect(snacks.single, isNotEmpty);
    });
  });

  group('sign-out', () {
    test('isolates the device: rows, passphrase, stamps and sync id', () async {
      state.settings = AppSettings(syncUserId: 'user_first');
      await addEntry('mine', updatedAt: 100);
      await secrets.write(SecretKeys.e2eePassphrase, 'oldpass1');
      await stamps.save(
        const SyncStamps(prefsUpdatedAt: 5, prefsDigest: 'x'),
      );
      final sync = build();
      // The bridge reports the signed-in user before it reports a sign-out.
      await sync.handleClerkUserChanged('user_first');

      await sync.handleClerkUserChanged(null);

      expect(await data.getAllEntries(), isEmpty);
      expect(await secrets.read(SecretKeys.e2eePassphrase), isNull);
      expect(stamps.stamps.prefsDigest, isNull);
      expect(state.settings.syncUserId, isNot('user_first'));
      expect(state.settings.syncUserId, startsWith('u_'));
      expect(state.settings.e2eeEnabled, isFalse);
      expect(state.settings.e2eePassphrase, isEmpty);
      expect(state.entries, isEmpty);
    });

    test('the plan the card shows names the unsynced work', () async {
      state.settings = AppSettings(syncUserId: 'user_first', lastCloudSyncAt: 10);
      await addEntry('mine', updatedAt: 500);
      final sync = build();

      final plan = await sync.signOutPlan();

      expect(plan.needsWarning, isTrue);
      expect(plan.unsyncedEntries, 1);
    });

    test('a signed-out cold start does not wipe the device', () async {
      state.settings = AppSettings(syncUserId: 'u_guest');
      await addEntry('mine', updatedAt: 100);
      final sync = build();

      await sync.handleClerkUserChanged(null);

      expect(await data.getAllEntries(), hasLength(1));
      expect(state.settings.syncUserId, 'u_guest');
    });
  });

  group('the E2EE passphrase', () {
    test('setup stores the passphrase once the cloud sample opened', () async {
      probeResult = const PassphraseProbeResult(
        ok: true,
        message: '',
        anyEncryptedRows: true,
        sampleVerified: true,
      );
      final sync = build();

      final outcome = await sync.setUpE2eePassphrase('longenough');

      expect(outcome.applied, isTrue);
      expect(await secrets.read(SecretKeys.e2eePassphrase), 'longenough');
      expect(state.settings.e2eeEnabled, isTrue);
      expect(state.settings.e2eePassphrase, 'longenough');
      expect(gateway.syncCalls, 1);
    });

    test('setup refuses a passphrase that does not open the account', () async {
      probeResult = const PassphraseProbeResult(
        ok: true,
        message: '',
        anyEncryptedRows: true,
        sampleVerified: false,
      );
      final sync = build();

      final outcome = await sync.setUpE2eePassphrase('longenough');

      expect(outcome.rejected, isTrue);
      expect(await secrets.read(SecretKeys.e2eePassphrase), isNull);
      expect(state.settings.e2eeEnabled, isFalse);
    });

    test('setup fails when the probe could not run', () async {
      probeResult = const PassphraseProbeResult(
        ok: false,
        message: 'سجّل الدخول أولاً',
        anyEncryptedRows: false,
        sampleVerified: false,
      );
      final sync = build();

      final outcome = await sync.setUpE2eePassphrase('longenough');

      expect(outcome.rejected, isTrue);
      expect(outcome.message, 'سجّل الدخول أولاً');
      expect(await secrets.read(SecretKeys.e2eePassphrase), isNull);
    });

    test('a change is a plain change: it stores the new passphrase',
        () async {
      state.settings = AppSettings(
        syncUserId: 'user_first',
        e2eeEnabled: true,
        e2eePassphrase: 'oldpass1',
      );
      probeResult = const PassphraseProbeResult(
        ok: true,
        message: '',
        anyEncryptedRows: true,
        sampleVerified: true,
      );
      final sync = build();

      final outcome = await sync.changeE2eePassphrase(
        currentPassphrase: 'oldpass1',
        newPassphrase: 'newpass1',
      );

      expect(outcome.applied, isTrue);
      expect(await secrets.read(SecretKeys.e2eePassphrase), 'newpass1');
      expect(state.settings.e2eePassphrase, 'newpass1');
    });

    test('a change with the wrong current passphrase is refused', () async {
      state.settings = AppSettings(
        syncUserId: 'user_first',
        e2eeEnabled: true,
        e2eePassphrase: 'oldpass1',
      );
      probeResult = const PassphraseProbeResult(
        ok: true,
        message: '',
        anyEncryptedRows: true,
        sampleVerified: false,
      );
      final sync = build();

      final outcome = await sync.changeE2eePassphrase(
        currentPassphrase: 'wrongpass',
        newPassphrase: 'newpass1',
      );

      expect(outcome.rejected, isTrue);
      expect(await secrets.read(SecretKeys.e2eePassphrase), isNull);
    });
  });

  group('the guest merge policy used by the coordinator', () {
    test('a guest id is what makes a device a guest', () {
      // The session's default id is a real account id, not a guest one.
      expect(GuestMergePolicy.isGuestSyncId('default_user'), isFalse);
      expect(GuestMergePolicy.isGuestSyncId(''), isTrue);
      expect(
        GuestMergePolicy.isGuestSyncId('${GuestMergePolicy.guestIdPrefix}abc'),
        isTrue,
      );
    });
  });
}

class _FakeCloudSyncGateway implements CloudSyncGateway {
  bool ok = true;
  String message = 'sync_ok';
  bool needsPassphrase = false;
  int syncCalls = 0;
  int deleteCalls = 0;

  @override
  Future<CloudSyncOutcome> sync(AppSettings settings) async {
    syncCalls++;
    return CloudSyncOutcome(
      ok: ok,
      message: message,
      needsPassphrase: needsPassphrase,
    );
  }

  @override
  Future<CloudSyncOutcome> deleteAllForUser(AppSettings settings) async {
    deleteCalls++;
    return const CloudSyncOutcome(ok: true, message: 'deleted');
  }
}
