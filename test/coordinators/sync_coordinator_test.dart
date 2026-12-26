import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/sync_stamp_service.dart';
import 'package:saaty_journal/services/sync_status.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/sync_coordinator.dart';
import 'package:saaty_journal/state/session_hooks.dart';

/// Seam B: the sync coordinator's own public API.
void main() {
  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late RecordingReminderGateway reminders;
  late AppSessionState state;
  late List<String> snacks;
  late int changed;
  late NoopCloudSyncGateway cloudSync;

  setUp(() {
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    reminders = RecordingReminderGateway();
    state = AppSessionState();
    snacks = [];
    changed = 0;
    cloudSync = const NoopCloudSyncGateway();
  });

  SyncCoordinator build({
    CloudSyncGateway? gateway,
    ClerkSessionGateway? clerk,
    SecureSecretStore? secrets,
  }) {
    final hooks = SessionHooks(
      onChanged: () => changed++,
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
        reminders: reminders,
        cloudSync: gateway ?? cloudSync,
        clerk: clerk,
        secrets: secrets,
      ),
      state: state,
      hooks: hooks,
    );
  }

  test('settings merged from the cloud replace the local copy', () async {
    final sync = build(gateway: _SettingsMergingCloudSyncGateway());

    await sync.runAutoCloudSync();

    // The merged row came down with the sync; the sync time is stamped on top
    // of it rather than on the settings it replaced.
    expect(state.settings.displayName, 'من السحابة');
    expect(state.settings.lastCloudSyncAt, isNotNull);
    expect(settingsStore.saved.displayName, 'من السحابة');
  });

  test('a successful sync pulls remote rows and stamps the sync time',
      () async {
    await data.upsertEntry(
      JournalEntry(
        id: 'remote',
        date: '2020-01-01',
        hour: 9,
        text: 'from cloud',
        category: 'work',
        mood: '😊',
      ),
    );
    final sync = build();

    await sync.runAutoCloudSync();

    expect(state.entries.single.id, 'remote');
    expect(state.settings.lastCloudSyncAt, isNotNull);
    expect(settingsStore.saved.lastCloudSyncAt, isNotNull);
    expect(changed, greaterThan(0));
  });

  test('a failed sync leaves local rows and the sync time untouched',
      () async {
    final sync = build(
      gateway: const NoopCloudSyncGateway(ok: false, message: "offline"),
    );
    final before = state.settings.lastCloudSyncAt;

    await sync.runAutoCloudSync();

    expect(state.entries, isEmpty);
    expect(state.settings.lastCloudSyncAt, before);
  });

  test('the manual sync reports the gateway message', () async {
    final sync = build(
      gateway: const NoopCloudSyncGateway(ok: false, message: 'no network'),
    );

    await sync.handleCloudSyncNow();

    expect(snacks, ['no network']);
  });

  test('resetting local data clears rows and keeps the given sync id',
      () async {
    state.settings = AppSettings(syncUserId: 'keep-me', displayName: 'Ahmed');
    await data.upsertEntry(
      JournalEntry(
        id: 'e1',
        date: '2020-01-01',
        hour: 9,
        text: 'old',
        category: 'work',
        mood: '😊',
      ),
    );
    final sync = build();

    await sync.resetLocalData(onboardingDone: true, keepSyncUserId: 'keep-me');

    expect(state.entries, isEmpty);
    expect(state.settings.syncUserId, 'keep-me');
    expect(state.settings.onboardingDone, isTrue);
    expect(await data.getAllEntries(), isEmpty);
  });

  test('a fresh sync id is generated when none is kept', () async {
    final sync = build();

    await sync.resetLocalData(onboardingDone: false);

    expect(state.settings.syncUserId, isNotEmpty);
    expect(state.settings.onboardingDone, isFalse);
  });

  test('clearSession wipes clerk session, secrets, stamps, and sync id',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      SharedPreferencesSyncStampStore.storageKey: '{"prefs":"stale"}',
    });
    final secrets = InMemorySecretStore();
    var clearedClerk = 0;
    await secrets.write(SecretKeys.e2eePassphrase, 'secret');
    state.settings = AppSettings(syncUserId: 'old-user', displayName: 'Ahmed');
    state.lastSyncMessage = 'synced';
    state.consecutiveSyncFailures = 3;
    state.syncStatus = SyncStatus.error;
    state.passphraseBannerDismissed = true;
    await data.upsertEntry(
      JournalEntry(
        id: 'e1',
        date: '2020-01-01',
        hour: 9,
        text: 'old',
        category: 'work',
        mood: '😊',
      ),
    );
    final sync = build(
      secrets: secrets,
      clerk: FakeClerkSessionGateway(
        isConfigured: true,
        isSignedIn: true,
        userId: 'clerk_1',
        onClearSession: () async => clearedClerk++,
      ),
    );

    await sync.resetLocalData(
      onboardingDone: false,
      keepSyncUserId: 'old-user',
      clearSession: true,
    );

    expect(clearedClerk, 1);
    expect(await secrets.read(SecretKeys.e2eePassphrase), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(SharedPreferencesSyncStampStore.storageKey), isNull);
    expect(await data.getAllEntries(), isEmpty);
    expect(state.settings.syncUserId, isNot('old-user'));
    expect(state.settings.onboardingDone, isFalse);
    expect(state.lastSyncMessage, isEmpty);
    expect(state.consecutiveSyncFailures, 0);
    expect(state.syncStatus, SyncStatus.idle);
    expect(state.passphraseBannerDismissed, isFalse);
  });

  test('deleting the cloud account keeps the current sync id', () async {
    state.settings = AppSettings(syncUserId: 'user-1');
    final sync = build();

    await sync.resetCloudAccount();

    expect(state.settings.syncUserId, 'user-1');
    expect(snacks.last, contains('إعادة ضبط'));
  });

  test('a failed cloud delete keeps local data', () async {
    state.settings = AppSettings(syncUserId: 'user-1');
    await data.upsertEntry(
      JournalEntry(
        id: 'e1',
        date: '2020-01-01',
        hour: 9,
        text: 'keep me',
        category: 'work',
        mood: '😊',
      ),
    );
    final sync = build(
      gateway: const NoopCloudSyncGateway(ok: false, message: 'denied'),
    );

    await sync.resetCloudAccount();

    expect(await data.getAllEntries(), hasLength(1));
    expect(snacks, ['denied']);
  });

  group('the Clerk gate on auto-sync', () {
    test('stays closed while Clerk is configured and signed out', () async {
      final counting = _CountingCloudSyncGateway();
      final sync = build(
        gateway: counting,
        clerk: const FakeClerkSessionGateway(
          isConfigured: true,
          isSignedIn: false,
        ),
      );

      expect(sync.canAutoSync, isFalse);
      await sync.runAutoCloudSync();
      sync.scheduleAutoCloudSync();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(counting.calls, 0);
    });

    test('opens once Clerk reports a signed-in user', () async {
      final counting = _CountingCloudSyncGateway();
      final sync = build(
        gateway: counting,
        clerk: const FakeClerkSessionGateway(
          isConfigured: true,
          isSignedIn: true,
        ),
      );

      expect(sync.canAutoSync, isTrue);
      await sync.runAutoCloudSync();

      expect(counting.calls, 1);
    });

    test('opens when Clerk is not configured at all', () async {
      final counting = _CountingCloudSyncGateway();
      final sync = build(gateway: counting);

      expect(sync.canAutoSync, isTrue);
      await sync.runAutoCloudSync();

      expect(counting.calls, 1);
    });

    test('manual sync binds a guest syncUserId to the signed-in Clerk user',
        () async {
      state.settings = AppSettings(syncUserId: 'u_guest_1');
      final counting = _CountingCloudSyncGateway();
      final sync = build(
        gateway: counting,
        clerk: const FakeClerkSessionGateway(
          isConfigured: true,
          isSignedIn: true,
          userId: 'user_real_1',
        ),
      );

      await sync.handleCloudSyncNow();

      expect(counting.calls, 1);
      expect(counting.lastSettings?.syncUserId, 'user_real_1');
      expect(state.settings.syncUserId, 'user_real_1');
    });

    test('manual sync blocks and keeps old id on holdLocalRows conflict',
        () async {
      state.settings = AppSettings(
        syncUserId: 'user_first',
        lastCloudSyncAt: 0,
      );
      await data.upsertEntry(
        JournalEntry(
          id: 'unsynced_1',
          date: '2026-12-25',
          hour: 10,
          text: 'local work',
          category: 'work',
          updatedAt: 1000,
        ),
      );
      final counting = _CountingCloudSyncGateway();
      final sync = build(
        gateway: counting,
        clerk: const FakeClerkSessionGateway(
          isConfigured: true,
          isSignedIn: true,
          userId: 'user_second',
        ),
      );

      await sync.handleCloudSyncNow();

      expect(counting.calls, 0);
      expect(state.settings.syncUserId, 'user_first');
      expect(state.syncStatus, SyncStatus.error);
      expect(snacks, isNotEmpty);
    });
  });
}

class _CountingCloudSyncGateway implements CloudSyncGateway {
  int calls = 0;
  AppSettings? lastSettings;

  @override
  Future<CloudSyncOutcome> sync(AppSettings settings) async {
    calls++;
    lastSettings = settings;
    return const CloudSyncOutcome(ok: true, message: 'sync_ok');
  }

  @override
  Future<CloudSyncOutcome> deleteAllForUser(AppSettings settings) async {
    calls++;
    return const CloudSyncOutcome(ok: true, message: 'deleted');
  }
}

class _SettingsMergingCloudSyncGateway implements CloudSyncGateway {
  @override
  Future<CloudSyncOutcome> sync(AppSettings settings) async => CloudSyncOutcome(
        ok: true,
        message: 'sync_ok',
        settings: settings.copyWith(displayName: 'من السحابة'),
      );

  @override
  Future<CloudSyncOutcome> deleteAllForUser(AppSettings settings) async =>
      const CloudSyncOutcome(ok: true, message: 'deleted');
}
