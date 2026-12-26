import 'dart:async';

import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../platform/sync_stamp_store.dart';
import '../../services/app_log.dart';
import '../../services/e2ee_passphrase_policy.dart';
import '../../services/e2ee_passphrase_service.dart';
import '../../services/guest_merge_policy.dart';
import '../../services/passphrase_probe.dart';
import '../../services/settings_service.dart';
import '../../services/sign_out_policy.dart';
import '../../services/sync_stamp_service.dart';
import '../../services/sync_status.dart';
import '../../services/sync_trigger_policy.dart';
import '../app_session_state.dart';
import '../session_hooks.dart';

/// Owns cloud sync: the automatic sync triggers, the manual sync button, the
/// E2EE passphrase flows, sign-in/sign-out isolation and account deletion.
///
/// Everything it touches arrives through [AppDependencies] or the shared
/// [AppSessionState]; it holds no global singletons of its own.
class SyncCoordinator {
  SyncCoordinator({
    required this.dependencies,
    required this.state,
    required this.hooks,
    SyncStampStore? stampStore,
    PassphraseProbe? passphraseProbe,
  })  : _stampStore = stampStore ?? const SharedPreferencesSyncStampStore(),
        _passphraseProbe = passphraseProbe ?? remotePassphraseProbe;

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;

  /// The prefs/wallet fingerprints this device last synced. Cleared whenever
  /// the rows behind them are cleared, so a fresh account cannot believe it is
  /// already in step.
  final SyncStampStore _stampStore;

  /// The "does this passphrase open the cloud?" check. Injected so the
  /// coordinator can be driven without a network.
  final PassphraseProbe _passphraseProbe;

  Timer? _debounce;
  Timer? _idlePoll;
  bool _syncing = false;
  bool _syncAgain = false;
  bool _clerkWasSignedIn = false;
  bool _disposed = false;

  E2eePassphraseService get _passphrases =>
      E2eePassphraseService(dependencies.secrets);

  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _idlePoll?.cancel();
  }

  bool get canAutoSync {
    if (dependencies.clerk.isConfigured) {
      return dependencies.clerk.isSignedIn;
    }
    return true;
  }

  // ---------- Triggers ----------

  /// Schedules a silent cloud sync after 2 seconds.
  ///
  /// One timer for the whole session: a burst of edits restarts it, so a run
  /// of saves costs one round-trip, not one per save.
  void scheduleAutoCloudSync() {
    if (_disposed || !canAutoSync) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      runAutoCloudSync();
    });
  }

  /// Starts the tray-idle poll: one round-trip every
  /// [SyncTriggerPolicy.idlePollMs] while the app is alive, skipped while the
  /// passphrase is missing and slowed down after failures.
  void startIdlePolling() {
    if (_disposed || _idlePoll != null) return;
    _idlePoll = Timer.periodic(
      const Duration(milliseconds: SyncTriggerPolicy.idlePollMs),
      (_) => unawaited(runIdlePoll()),
    );
  }

  /// One idle-poll tick.
  Future<void> runIdlePoll() async {
    if (_disposed || !canAutoSync) return;
    if (!SyncTriggerPolicy.idlePollAllowed(state.syncStatus)) return;
    if (_isBackingOff()) return;
    await runAutoCloudSync();
  }

  /// A window refocus or an app resume.
  ///
  /// Coalesced by [SyncTriggerPolicy.focusCooldownMs] so switching between two
  /// windows is not a request per switch, and held off while a failure is
  /// still backing off.
  Future<void> handleWindowFocused() async {
    if (_disposed || !canAutoSync) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!SyncTriggerPolicy.shouldSyncOnFocus(
      nowMs: now,
      lastAttemptAtMs: state.lastSyncAttemptAt,
    )) {
      return;
    }
    if (_isBackingOff()) return;
    await runAutoCloudSync();
  }

  bool _isBackingOff() => SyncTriggerPolicy.isBackingOff(
        nowMs: DateTime.now().millisecondsSinceEpoch,
        lastAttemptAtMs: state.lastSyncAttemptAt,
        consecutiveFailures: state.consecutiveSyncFailures,
      );

  SyncStatus _beginAttempt() {
    final previous = state.syncStatus;
    state.lastSyncAttemptAt = DateTime.now().millisecondsSinceEpoch;
    _setStatus(SyncStatus.syncing);
    return previous;
  }

  void _setStatus(SyncStatus status) {
    if (_disposed) return;
    state.syncStatus = status;
    hooks.onChanged();
  }

  // ---------- Round-trips ----------

  /// Runs one silent sync, coalescing overlapping requests into a re-run.
  Future<void> runAutoCloudSync() async {
    if (_disposed || !canAutoSync) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      if (!await _ensureSignedInUserBound()) return;
      if (_disposed) return;
      final previous = _beginAttempt();
      final res = await dependencies.cloudSync.sync(state.settings);
      await _applyOutcome(res, previousStatus: previous);
    } catch (e, st) {
      logError('autoCloudSync', e, st);
      if (!_disposed) {
        state.consecutiveSyncFailures++;
        _setStatus(SyncStatus.error);
      }
    } finally {
      _syncing = false;
      if (_syncAgain && !_disposed) {
        _syncAgain = false;
        unawaited(runAutoCloudSync());
      }
    }
  }

  Future<void> handleCloudSyncNow() async {
    if (_disposed) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    CloudSyncOutcome? res;
    try {
      if (!await _ensureSignedInUserBound()) return;
      if (_disposed) return;
      final previous = _beginAttempt();
      res = await dependencies.cloudSync.sync(state.settings);
      await _applyOutcome(res, previousStatus: previous);
    } catch (e, st) {
      logError('cloudSyncNow', e, st);
      if (!_disposed) {
        state.consecutiveSyncFailures++;
        _setStatus(SyncStatus.error);
      }
    } finally {
      _syncing = false;
      if (_syncAgain && !_disposed) {
        _syncAgain = false;
        unawaited(runAutoCloudSync());
      }
    }
    if (!_disposed) {
      hooks.showSnack(res?.message ?? 'تعذر الاتصال بالسحابة.');
    }
  }

  /// Applies one round-trip: rows, merged settings, sync time and status.
  Future<void> _applyOutcome(
    CloudSyncOutcome res, {
    required SyncStatus previousStatus,
  }) async {
    if (_disposed) return;
    state.lastSyncMessage = res.message;
    if (!res.ok) {
      // Preserve any remote prefs merged during a partial sync so the next
      // run does not overwrite them with stale local values.
      if (res.settings != null) {
        state.settings = res.settings!;
        await dependencies.settings.saveSettings(state.settings);
      }
      state.consecutiveSyncFailures++;
      _setStatus(SyncStatus.error);
      return;
    }
    state.consecutiveSyncFailures = 0;
    state.entries = await dependencies.data.getAllEntries();
    state.goals = await dependencies.data.getAllGoals();
    state.healthLogs = await dependencies.data.getAllHealthLogs();
    state.pomodoroSessions = await dependencies.data.getAllPomodoroSessions();
    state.countdowns = await dependencies.data.getAllCountdowns();
    state.habits = await dependencies.data.getAllHabits();
    state.habitCheckins = await dependencies.data.getAllHabitCheckins();
    await hooks.reopenDueMilestones();
    // A pulled prefs/wallet row arrives merged; the settings that were sent up
    // are the ones it was merged into.
    state.settings = (res.settings ?? state.settings).copyWith(
      lastCloudSyncAt: DateTime.now().millisecondsSinceEpoch,
    );
    await dependencies.settings.saveSettings(state.settings);
    unawaited(hooks.refreshWidgets());
    if (res.needsPassphrase) {
      // A condition the user has not dismissed yet re-opens the banner.
      if (previousStatus != SyncStatus.needsPassphrase) {
        state.passphraseBannerDismissed = false;
      }
      _setStatus(SyncStatus.needsPassphrase);
    } else {
      _setStatus(SyncStatus.ok);
    }
  }

  // ---------- Passphrase ----------

  /// Hides the banner until the next time the condition appears.
  void dismissPassphraseBanner() {
    if (_disposed) return;
    state.passphraseBannerDismissed = true;
    hooks.onChanged();
  }

  /// First setup: verify the candidate against the account's ciphertext, then
  /// store it in the OS secret store and pull.
  ///
  /// With no encrypted rows in the account there is nothing to verify and the
  /// setup succeeds immediately.
  Future<E2eePassphraseOutcome> setUpE2eePassphrase(String passphrase) async {
    final value = passphrase.trim();
    final inputCheck = E2eePassphrasePolicy.planSetup(
      passphrase: value,
      anyEncryptedRows: false,
      sampleVerified: true,
    );
    if (!inputCheck.allowed) {
      return E2eePassphraseOutcome.rejected(inputCheck.reason);
    }
    final probe = await _passphraseProbe(value, state.settings);
    if (!probe.ok) {
      return E2eePassphraseOutcome.rejected(probe.message);
    }
    final plan = E2eePassphrasePolicy.planSetup(
      passphrase: value,
      anyEncryptedRows: probe.anyEncryptedRows,
      sampleVerified: probe.sampleVerified,
    );
    if (!plan.allowed) {
      return E2eePassphraseOutcome.rejected(plan.reason);
    }
    if (!await _passphrases.saveVerified(value)) {
      return const E2eePassphraseOutcome.rejected(
        'تعذر حفظ كلمة المرور في مخزن الجهاز الآمن، فمش هنفعّل التشفير.',
      );
    }
    await _adoptPassphrase(value);
    await runAutoCloudSync();
    return const E2eePassphraseOutcome.applied(
      'تم تفعيل التشفير ✓ — من هنا لقدام كل حاجة بتروح السحابة مشفّرة.',
    );
  }

  /// Changes the passphrase.
  ///
  /// A change is a plain change: nothing is re-encrypted, so rows already
  /// encrypted with the old passphrase stay on it (#35). The remote check only
  /// confirms the current passphrase opens what the account already holds.
  Future<E2eePassphraseOutcome> changeE2eePassphrase({
    required String currentPassphrase,
    required String newPassphrase,
  }) async {
    final current = currentPassphrase.trim();
    final next = newPassphrase.trim();
    final plan = E2eePassphrasePolicy.planChange(
      currentPassphrase: current,
      newPassphrase: next,
    );
    if (!plan.allowed) {
      return E2eePassphraseOutcome.rejected(plan.reason);
    }
    final probe = await _passphraseProbe(current, state.settings);
    if (!probe.ok) {
      return E2eePassphraseOutcome.rejected(probe.message);
    }
    if (probe.anyEncryptedRows && !probe.sampleVerified) {
      return const E2eePassphraseOutcome.rejected(
        'كلمة المرور الحالية مش بتفتح السجلات المشفّرة في حسابك.',
      );
    }
    final applied = await _passphrases.applyChange(
      plan: plan,
      newPassphrase: next,
    );
    if (!applied) {
      return const E2eePassphraseOutcome.rejected(
        'تعذر حفظ كلمة المرور الجديدة في مخزن الجهاز الآمن.',
      );
    }
    await _adoptPassphrase(next);
    await runAutoCloudSync();
    return const E2eePassphraseOutcome.applied('تم تغيير كلمة مرور التشفير ✓');
  }

  /// Puts [passphrase] into the session, after the secret store took it.
  ///
  /// The in-memory settings are written first so `AppController.updateSettings`
  /// sees a value it already holds: any other path that tries to write a
  /// different passphrase is dropped there.
  Future<void> _adoptPassphrase(String passphrase) async {
    final updated = state.settings.copyWith(
      e2eeEnabled: true,
      e2eePassphrase: passphrase,
    );
    state.settings = updated;
    state.passphraseBannerDismissed = false;
    await hooks.updateSettings(updated);
    unawaited(hooks.syncCrossDevice());
  }

  // ---------- Sign-in / sign-out ----------

  /// What a sign-out would discard, for the dialog shown before it happens.
  Future<SignOutPlan> signOutPlan() => _unsyncedPlan();

  Future<SignOutPlan> _unsyncedPlan() async {
    final entries = await dependencies.data.getAllEntries();
    final sessions = await dependencies.data.getAllPomodoroSessions();
    final goals = await dependencies.data.getAllGoals();
    return SignOutPolicy.plan(
      entries: entries,
      sessions: sessions,
      goals: goals,
      lastCloudSyncAt: state.settings.lastCloudSyncAt,
    );
  }

  Future<bool> _ensureSignedInUserBound() async {
    if (!dependencies.clerk.isConfigured || !dependencies.clerk.isSignedIn) {
      return true;
    }
    final clerkUid = dependencies.clerk.userId?.trim() ?? '';
    if (clerkUid.isEmpty) return true;
    if (state.settings.syncUserId.trim() == clerkUid) return true;
    return _reconcileSignedInUser(clerkUid);
  }

  Future<bool> _reconcileSignedInUser(String uid) async {
    _clerkWasSignedIn = true;
    final previousId = state.settings.syncUserId;
    final wasGuest = GuestMergePolicy.isGuestSyncId(previousId);
    final accountChanged = !wasGuest && previousId.trim() != uid;
    final plan = GuestMergePolicy.decide(
      wasGuest: wasGuest,
      accountChanged: accountChanged,
      localHasRows: await _hasLocalRows(),
      localHasUnsyncedChanges: (await _unsyncedPlan()).needsWarning,
    );
    if (plan.blocksSync) {
      // Nothing is uploaded and nothing is deleted: one account's rows must
      // not land in another, and they are not ours to throw away either.
      state.lastSyncMessage = plan.reason;
      _setStatus(SyncStatus.error);
      hooks.showSnack(plan.reason);
      return false;
    }
    if (plan.clearsLocalRows) {
      await _clearAccountData();
    }
    if (state.settings.syncUserId.trim() != uid) {
      await hooks.updateSettings(state.settings.copyWith(syncUserId: uid));
    }
    if (plan.reason.isNotEmpty) hooks.showSnack(plan.reason);
    return true;
  }

  /// Called when the Clerk signed-in user changes.
  ///
  /// Signed in: a device that was a guest merges its rows up through the normal
  /// last-write-wins sync (the passphrase guard inside the round-trip holds the
  /// upload back when the account's ciphertext cannot be read). A device that
  /// belonged to another account never carries that account's rows across.
  /// Signed out: the device is isolated before the next account can sign in.
  Future<void> handleClerkUserChanged(String? clerkUserId) async {
    final uid = clerkUserId?.trim() ?? '';
    if (uid.isNotEmpty) {
      if (!await _reconcileSignedInUser(uid)) return;
      // Signed in: pull the latest cloud data right away.
      await runAutoCloudSync();
      return;
    }
    _debounce?.cancel();
    // Only a session that was signed in has data to isolate.
    if (!_clerkWasSignedIn) return;
    _clerkWasSignedIn = false;
    final lost = await _unsyncedPlan();
    await _clearAccountData();
    if (lost.needsWarning) hooks.showSnack(lost.warningMessage);
  }

  Future<bool> _hasLocalRows() async {
    final entries = await dependencies.data.getAllEntries();
    if (entries.isNotEmpty) return true;
    final goals = await dependencies.data.getAllGoals();
    if (goals.isNotEmpty) return true;
    final sessions = await dependencies.data.getAllPomodoroSessions();
    return sessions.isNotEmpty;
  }

  /// Removes everything on this device that belongs to the account that just
  /// left: rows, sync stamps, the passphrase and the sync id.
  ///
  /// The passphrase goes with the account: leaving it behind would encrypt the
  /// next account's rows with a key from the previous one.
  Future<void> _clearAccountData() async {
    try {
      await dependencies.data.clearAllData();
    } catch (e, st) {
      logError('signOutRows', e, st);
    }
    await _stampStore.clear();
    await _passphrases.clear();
    final fresh = state.settings.copyWith(
      syncUserId: SettingsService.newSyncId(),
      e2eeEnabled: false,
      e2eePassphrase: '',
    );
    state.settings = fresh;
    await dependencies.settings.saveSettings(fresh);
    state.entries = [];
    state.goals = [];
    state.healthLogs = [];
    state.pomodoroSessions = [];
    state.countdowns = [];
    state.habits = [];
    state.habitCheckins = [];
    state.claimedDailyQuestIds = {};
    state.todayCalendarEvents = [];
    state.focusMinutesToday = 0;
    state.pomodorosToday = 0;
    state.currentGoalId = null;
    state.currentMilestoneId = null;
    state.lastSyncMessage = '';
    state.consecutiveSyncFailures = 0;
    state.syncStatus = SyncStatus.idle;
    state.passphraseBannerDismissed = false;
    hooks.onChanged();
  }

  // ---------- Reset ----------

  /// Wipes all local data (rows + Saaty preferences) and returns the app to a
  /// fresh session.
  ///
  /// When [clearSession] is true (a full device wipe from Settings), Clerk is
  /// signed out, `clerk_sdk.json` is deleted, sync stamps and OS secrets are
  /// cleared, and a fresh `syncUserId` is generated so nothing remains on the
  /// device. When [clearSession] is false (used by cloud account reset), the
  /// Clerk session and E2EE passphrase stay intact.
  Future<void> resetLocalData({
    required bool onboardingDone,
    String? keepSyncUserId,
    bool clearSession = false,
  }) async {
    if (clearSession) {
      _clerkWasSignedIn = false;
      try {
        await dependencies.clerk.signOutAndClearSession();
      } catch (e, st) {
        logError('resetLocalData.clerk', e, st);
      }
      await _stampStore.clear();
      try {
        await dependencies.secrets.deleteAll();
      } catch (e, st) {
        logError('resetLocalData.secrets', e, st);
      }
    }
    try {
      await dependencies.data.clearAllData();
      await dependencies.settings.resetLocalPrefs();
    } catch (e, st) {
      logError('resetLocalData', e, st);
    }
    final uid = clearSession ? '' : (keepSyncUserId?.trim() ?? '');
    final fresh = AppSettings(
      syncUserId: uid.isEmpty ? SettingsService.newSyncId() : uid,
      onboardingDone: onboardingDone,
      e2eeEnabled: clearSession ? false : state.settings.e2eeEnabled,
      e2eePassphrase: clearSession ? '' : state.settings.e2eePassphrase,
    );
    state.settings = fresh;
    await dependencies.settings.saveSettings(fresh);
    state.entries = [];
    state.goals = [];
    state.healthLogs = [];
    state.pomodoroSessions = [];
    state.countdowns = [];
    state.habits = [];
    state.habitCheckins = [];
    state.claimedDailyQuestIds = {};
    state.todayCalendarEvents = [];
    state.focusMinutesToday = 0;
    state.pomodorosToday = 0;
    state.currentGoalId = null;
    state.currentMilestoneId = null;
    state.lastStreakRepairMonth = null;
    if (clearSession) {
      state.lastSyncMessage = '';
      state.consecutiveSyncFailures = 0;
      state.syncStatus = SyncStatus.idle;
      state.passphraseBannerDismissed = false;
    }
    state.tabIndex = 0;
    state.cinemaMode = false;
    state.unlocked = true;
    hooks.onChanged();
    await hooks.rescheduleReminders();
    await hooks.refreshWidgets();
  }

  /// Deletes the signed-in user's cloud rows, then wipes local data.
  Future<void> resetCloudAccount() async {
    final res = await dependencies.cloudSync.deleteAllForUser(state.settings);
    if (!res.ok) {
      hooks.showSnack(res.message);
      return;
    }
    await resetLocalData(
      onboardingDone: true,
      keepSyncUserId: state.settings.syncUserId,
    );
    hooks.showSnack('تم إعادة ضبط الحساب بالكامل (الجهاز + السحابة)');
  }
}
