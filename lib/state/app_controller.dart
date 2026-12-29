import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import '../models/app_tabs.dart';
import '../platform/desktop/desktop_window_service.dart';
import '../platform/platform.dart';
import 'app_session_state.dart';
import 'pomodoro_timer.dart';
import 'coordinators/calendar_controller.dart';
import 'coordinators/countdown_controller.dart';
import 'coordinators/habits_controller.dart';
import 'coordinators/journal_goals_controller.dart';
import 'coordinators/reminder_coordinator.dart';
import 'coordinators/desktop_shell_controller.dart';
import 'coordinators/sync_coordinator.dart';
import 'coordinators/timer_session_controller.dart';
import 'session_hooks.dart';
import '../services/app_log.dart';
import '../services/daily_quest_service.dart';
import '../services/e2ee_passphrase_policy.dart';
import '../services/notion_service.dart';
import '../services/settings_service.dart';
import '../services/sign_out_policy.dart';
import '../services/streak_service.dart';
import '../services/sync_status.dart';
import '../services/update_check_service.dart';
import '../services/focus_widget_state.dart';
import '../services/widget_service.dart';

/// Holds all app state and actions. The UI listens to this object.
class AppController extends ChangeNotifier {
  AppController({AppDependencies? dependencies, AppSessionState? state})
      : dependencies = dependencies ?? AppDependencies.current,
        state = state ?? AppSessionState() {
    _hooks = SessionHooks(
      onChanged: _notify,
      refreshWidgets: _refreshWidgets,
      showSnack: showSnack,
      showSnackBar: showSnackBar,
      scheduleCloudSync: () => sync.scheduleAutoCloudSync(),
      syncStreakRiskReminder: _syncStreakRiskReminder,
      syncGoalDeadlineReminders: _syncGoalDeadlineReminders,
      syncCrossDevice: () => timer.syncCrossDeviceConnection(),
      reopenDueMilestones: () => journal.reopenDueMilestones(),
      navigatorContext: () => navigatorKey.currentContext,
      updateSettings: updateSettings,
      rescheduleReminders: rescheduleRemindersNow,
    );
    sync = SyncCoordinator(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
    );
    timer = TimerSessionController(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
    );
    // The widget face follows the session itself, not the app-level notify:
    // start, pause, finish and cancel do not all reach `_notify()`, and a
    // session that starts while cinema mode is already on reached nothing at
    // all (#168). The push is signature-guarded, so a tick costs no write.
    timer.addListener(_syncFocusWidgetIfChanged);
    journal = JournalGoalsController(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
    );
    // Desktop only: a lost focus or a minimised window is evidence about
    // attention, not absence, so it is measured into `unfocused_sec` on the
    // session row and never into `away_sec` (#92).
    final window = this.dependencies.window;
    if (window is DesktopWindowService) {
      window.onFocusChanged(
        (focused) => focused
            ? timer.noteWindowFocused()
            : timer.noteWindowUnfocused(),
      );
    }
    habits = HabitsController(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
    );
    countdown = CountdownController(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
    );
    calendar = CalendarController(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
    );
    desktopShell = DesktopShellController(
      dependencies: this.dependencies,
      onOpenCheckin: _openCheckinFromTray,
      onTogglePomodoro: togglePomodoroFromMiniMode,
      onToggleMiniMode: () => unawaited(toggleMiniMode()),
      onLockNow: lockNow,
      isCountdownEnabled: () => this.state.settings.trayCountdown,
      isInMiniMode: () => this.dependencies.miniMode.isMiniMode,
      onQuit: _quitFromDesktop,
      isLockEnabled: () => lockActive,
      isTimerRunning: () => timer.timer.running,
      readTaskText: () => this.state.currentTask,
      readRemainingSeconds: () => timer.timer.remainingSec,
      saveCloseToTrayChoice: _saveCloseToTrayChoice,
      beforeQuit: () => timer.tombstoneOwnedIfOver(),
    );
    reminders = ReminderCoordinator(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
      journal: journal,
      openCheckinSheet: (context, {hour, dateKey}) =>
          openCheckinSheet(context, hour: hour, dateKey: dateKey),
      onOpenRecap: () => setTab(3),
    );
  }

  final AppDependencies dependencies;

  /// Root session state. The facade owns it; coordinators mutate it.
  final AppSessionState state;

  late final SessionHooks _hooks;

  /// Cloud sync: debounced background sync, manual sync and Clerk bridging.
  late final SyncCoordinator sync;

  /// Focus session: floating timer, cinema mode and Pomodoro recording.
  late final TimerSessionController timer;

  /// Journal entries, goals, streaks and the current selection.
  late final JournalGoalsController journal;

  /// The habit tracker: create, rename, archive, tick (#103).
  late final HabitsController habits;

  /// The countdown dates the home screen shows.
  late final CountdownController countdown;

  /// Google Calendar connection and today's events cache.
  late final CalendarController calendar;

  /// Reminder scheduling: notifications, streak risk and overlay alarms.
  late final ReminderCoordinator reminders;

  /// Desktop window and tray lifecycle. Inert on platforms without a shell.
  late final DesktopShellController desktopShell;

  PlatformCapabilities get capabilities => dependencies.capabilities;
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  // Session state, exposed for the UI and read by the coordinators.
  AppSettings get settings => state.settings;

  int get tabIndex => state.tabIndex;

  bool get loading => state.loading;

  bool get unlocked => state.unlocked;

  List<JournalEntry> get entries => state.entries;

  List<Goal> get goals => state.goals;

  List<HealthLog> get healthLogs => state.healthLogs;

  List<PomodoroSession> get pomodoroSessions => state.pomodoroSessions;

  List<Countdown> get countdowns => state.countdowns;

  List<HabitWeek> get habitWeeks => habits.weeks();

  List<Habit> get archivedHabits => habits.archived;

  void toggleHabitToday(Habit habit) => unawaited(habits.toggleToday(habit));

  void saveHabit({
    Habit? existing,
    String? name,
    String? emoji,
    int? targetPerWeek,
  }) {
    if (existing == null) {
      unawaited(
        habits.createHabit(
          name: name ?? '',
          emoji: emoji,
          targetPerWeek: targetPerWeek ?? 7,
        ),
      );
    } else {
      unawaited(
        habits.updateHabit(
          existing,
          name: name,
          emoji: emoji,
          targetPerWeek: targetPerWeek,
        ),
      );
    }
  }

  void archiveHabit(Habit habit) => unawaited(habits.archiveHabit(habit));

  void deleteHabit(Habit habit) => unawaited(habits.deleteHabit(habit));

  List<CalendarEventItem> get todayCalendarEvents => state.todayCalendarEvents;

  String get currentTask => state.currentTask;

  String? get currentGoalId => state.currentGoalId;

  String? get currentMilestoneId => state.currentMilestoneId;

  int get focusMinutesToday => state.focusMinutesToday;

  int get pomodorosToday => state.pomodorosToday;

  bool get cinemaMode => state.cinemaMode;

  bool get aodActive => timer.aodActive;

  void setAodActive(bool active) => timer.setAodActive(active);

  bool get flipClockFullScreen => timer.flipClockFullScreen;

  void setFlipClockFullScreen(bool active) =>
      timer.setFlipClockFullScreen(active);

  /// Whether the deferred content rows have finished loading.
  bool get contentLoaded => state.contentLoaded;

  bool get activeTimerRunning => state.activeTimerRunning;

  bool get timerMinimized => state.timerMinimized;

  ValueNotifier<int> get floatingTimerRemainingSec =>
      state.floatingTimerRemainingSec;

  int get activeTimerRemainingSec => state.activeTimerRemainingSec;

  String get activeTimerPhaseLabel => state.activeTimerPhaseLabel;

  String get activeTimerTaskLabel => state.activeTimerTaskLabel;

  int get autoStartPomodoroSignal => state.autoStartPomodoroSignal;

  Set<String> get claimedDailyQuestIds => state.claimedDailyQuestIds;

  UpdateInfo? get availableUpdate => state.availableUpdate;

  String? get lastStreakRepairMonth => state.lastStreakRepairMonth;

  bool _disposed = false;

  Future<void>? _shellBootstrapFuture;
  bool _hasPendingClerkUser = false;
  String? _pendingClerkUserId;

  final Completer<void> _contentSettled = Completer<void>();
  StreamSubscription<Uri?>? _widgetClickSub;
  Timer? _startupBgTimer;
  Timer? _startupSyncTimer;
  Timer? _snackBarSafetyTimer;

  /// Resolves once the startup content phase has finished, or has failed.
  Future<void> get contentSettled => _contentSettled.future;

  @override
  void dispose() {
    _disposed = true;
    _startupBgTimer?.cancel();
    _startupBgTimer = null;
    _startupSyncTimer?.cancel();
    _startupSyncTimer = null;
    _snackBarSafetyTimer?.cancel();
    _snackBarSafetyTimer = null;
    _widgetClickSub?.cancel();
    _widgetClickSub = null;
    dependencies.miniMode.clearStateChanged();
    desktopShell.dispose();
    timer.removeListener(_syncFocusWidgetIfChanged);
    timer.dispose();
    sync.dispose();
    reminders.dispose();
    state.dispose();
    super.dispose();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
    _syncFocusWidgetIfChanged();
  }

  /// Last face pushed to the focus widget (#168). Compared before every push
  /// so a ticking session does not rewrite shared preferences once a second.
  String? _focusWidgetSignature;

  /// Pushes the focus widget face when the session state that the widget shows
  /// actually changed: start, pause, resume, phase change, end, a handover to
  /// another device, or a stale owner lease.
  void _syncFocusWidgetIfChanged() {
    if (!capabilities.supportsHomeWidgets) return;
    try {
      final snapshot = buildFocusWidgetSnapshot(
        phase: timer.phase,
        running: timer.running,
        remainingSec: timer.remainingSec,
        endEpochMs: timer.endTimeEpochMs,
        sessionInProgress: timer.sessionInProgress,
        remoteOwner: timer.isRemoteControlled,
        remoteLeaseStale: timer.isRemoteLeaseStale,
        focusMinutes: settings.focusMinutes,
      );
      if (snapshot.signature == _focusWidgetSignature) return;
      _focusWidgetSignature = snapshot.signature;
      unawaited(WidgetService.syncFocusWidget(snapshot));
    } catch (e, st) {
      logError('syncFocusWidgetIfChanged', e, st);
    }
  }

  StreakSummary get streakSummary => state.streakSummary;

  bool get lockActive => settings.appLockEnabled && settings.pinHash.isNotEmpty;

  // ---------- Mini Mode (#33) ----------

  /// True while the single window is showing the Mini Mode surface.
  bool get miniModeActive => state.miniModeActive;

  MiniModeStyle get miniModeStyle => dependencies.miniMode.style;

  bool get miniModeAlwaysOnTop => dependencies.miniMode.alwaysOnTop;

  int get pomodoroControlSignal => state.pomodoroControlSignal;

  PomodoroControlCommand get pomodoroControlCommand =>
      state.pomodoroControlCommand;

  Future<void> exitMiniMode() => dependencies.miniMode.exitMiniMode();

  Future<void> setMiniModeSurface(MiniModeSurface surface) =>
      dependencies.miniMode.setSurface(surface);

  Future<void> setMiniModeAlwaysOnTop(bool alwaysOnTop) =>
      dependencies.miniMode.setAlwaysOnTop(alwaysOnTop);

  /// Toggles start/pause on behalf of the mini surface or the tray.
  void togglePomodoroFromMiniMode() {
    timer.toggleStartPause();
  }

  void _onMiniModeChanged() {
    if (_disposed) return;
    state.miniModeActive = dependencies.miniMode.isMiniMode;
    _notify();
    unawaited(desktopShell.refreshTray());
  }

  // ---------- Background cloud sync ----------

  /// Schedules a silent cloud sync after 2 seconds.
  void scheduleAutoCloudSync() => sync.scheduleAutoCloudSync();

  Future<void> runAutoCloudSync() => sync.runAutoCloudSync();

  /// What the shell banner and the settings card show (#35).
  SyncStatus get syncStatus => state.syncStatus;

  /// The last sync message, so the card can explain the status.
  String get lastSyncMessage => state.lastSyncMessage;

  /// True while the account holds rows this device cannot open and the user
  /// has not dismissed the banner for this run of the app.
  bool get showPassphraseBanner =>
      state.syncStatus == SyncStatus.needsPassphrase &&
      !state.passphraseBannerDismissed;

  void dismissPassphraseBanner() => sync.dismissPassphraseBanner();

  /// A window refocus or an app resume. The coordinator decides whether it is
  /// worth a round-trip.
  Future<void> notifyWindowFocused() => sync.handleWindowFocused();

  /// First E2EE setup, from onboarding, the banner or settings.
  Future<E2eePassphraseOutcome> setUpE2eePassphrase(String passphrase) =>
      sync.setUpE2eePassphrase(passphrase);

  /// A passphrase change. A plain change: nothing is re-encrypted.
  Future<E2eePassphraseOutcome> changeE2eePassphrase({
    required String currentPassphrase,
    required String newPassphrase,
  }) =>
      sync.changeE2eePassphrase(
        currentPassphrase: currentPassphrase,
        newPassphrase: newPassphrase,
      );

  /// What a sign-out would discard, for the warning shown before it happens.
  Future<SignOutPlan> signOutPlan() => sync.signOutPlan();

  // ---------- Journal, goals and streaks ----------

  bool get canRepairStreakThisMonth => journal.canRepairStreakThisMonth;

  List<DailyQuest> get todayDailyQuests => journal.todayDailyQuests;

  String get currentSubtaskLabel => journal.currentSubtaskLabel;

  // ---------- Startup ----------

  /// Boots the session.
  ///
  /// [awaitContent] keeps the old "everything is loaded when this resolves"
  /// contract, which tests and non-UI callers rely on. The app passes `false`:
  /// the shell only needs the settings and the lock/onboarding destination, and
  /// the rows land behind it.
  Future<void> init({bool awaitContent = true}) async {
    _shellBootstrapFuture = _bootstrapShell();
    await _shellBootstrapFuture;
    await _flushPendingClerkUser();
    desktopShell.setCloseToTray(state.settings.closeToTray);
    await desktopShell.initialize();
    dependencies.miniMode.onStateChanged(_onMiniModeChanged);
    await dependencies.miniMode.setStyle(
      miniModeStyleFromKey(state.settings.miniModeStyle),
    );
    // The session belongs to the app, not to a screen: a Pomodoro that was
    // running when the app closed resumes its tick here, before any surface
    // mounts (checking the server first when cross-device sync is enabled).
    await timer.restorePersistedSession();
    // If no active or paused session was restored, keep the idle timer aligned
    // with the saved focusMinutes setting instead of a hardcoded default.
    timer.syncPhaseLengthFromSettings(notify: true);
    unawaited(timer.syncCrossDeviceConnection());
    // The tray-idle poll keeps a machine that is left running in step with the
    // other devices (#35).
    sync.startIdlePolling();
    _scheduleStartupFollowUps();
    final content = _bootstrapContent();
    if (awaitContent) {
      await content;
    } else {
      unawaited(content);
    }
  }

  /// Phase 1: the only startup work the first frame waits for.
  ///
  /// Everything here is a SharedPreferences read - the store is already open in
  /// memory - plus the one-time pomodoro migration, which has to finish before
  /// anything else can write settings. What this loads is what decides the
  /// destination: onboarding or the shell, locked or unlocked.
  Future<void> _bootstrapShell() async {
    try {
      var loadedSettings = await dependencies.settings.loadSettings();
      final stats = await dependencies.settings.loadTodayStats();
      // One-time move of old pomodoros into the lifetime counter. It runs here,
      // ahead of every other settings write, so it cannot race the settings
      // read it is based on.
      final migration = SettingsService.migrateTotalPomodoros(
        totalPomodoros: loadedSettings.totalPomodoros,
        todayPomodoros: stats['pomodoros'] ?? 0,
        alreadyMigrated: loadedSettings.pomodoroMigrated,
      );
      if (migration.total != loadedSettings.totalPomodoros ||
          !loadedSettings.pomodoroMigrated) {
        loadedSettings = loadedSettings.copyWith(
          totalPomodoros: migration.total,
          pomodoroMigrated: migration.migrated,
        );
        await dependencies.settings.saveSettings(loadedSettings);
      }

      state.settings = loadedSettings;
      state.focusMinutesToday = stats['focusMinutes'] ?? 0;
      state.pomodorosToday = stats['pomodoros'] ?? 0;
      state.unlocked = !(loadedSettings.appLockEnabled &&
          loadedSettings.pinHash.isNotEmpty);

      // Two more preference reads, kept in phase 1 because the shell can act on
      // them before the rows arrive: a quest claimed twice pays its XP twice,
      // and a repair the user already spent this month must not be offered
      // again.
      state.claimedDailyQuestIds = await DailyQuestService.loadClaimedToday();
      try {
        final prefs = await SharedPreferences.getInstance();
        state.lastStreakRepairMonth =
            prefs.getString(StreakService.lastRepairMonthPrefsKey);
      } catch (_) {}
    } catch (e, st) {
      logError('initApp.shell', e, st);
    } finally {
      state.loading = false;
      _notify();
    }
  }

  /// Phase 2: the rows behind the shell.
  ///
  /// The lists are published in one shot so a half-loaded session never reaches
  /// a screen, and a read that a local save overtook is repeated instead of
  /// overwriting that save. [AppSessionState.contentLoaded] flips in `finally`,
  /// so a failure shows the real (empty) screens rather than loading forever.
  Future<void> _bootstrapContent() async {
    final bootSettings = state.settings;
    try {
      // Remove old deleted rows (tombstones) so the database stays small. This
      // is also the first database open, which is why it is not in phase 1.
      try {
        await dependencies.data.purgeOldTombstones();
      } catch (e, st) {
        logError('purgeOldTombstones', e, st);
      }

      for (var attempt = 0; attempt < 2; attempt++) {
        final epoch = state.contentEpoch;
        final todayKey = formatDateKey(DateTime.now());
        final entries = await dependencies.data.getAllEntries();
        final goals = await dependencies.data.getAllGoals();
        final calendarEvents =
            await dependencies.data.getCalendarEventsForDate(todayKey);
        final healthLogs = await dependencies.data.getAllHealthLogs();
        final pomodoroSessions =
            await dependencies.data.getAllPomodoroSessions();
        final countdowns = await dependencies.data.getAllCountdowns();
        final habits = await dependencies.data.getAllHabits();
        final habitCheckins = await dependencies.data.getAllHabitCheckins();
        // A save landed while we were reading: read again rather than publish a
        // snapshot that predates it.
        if (epoch != state.contentEpoch && attempt == 0) continue;

        state.entries = entries;
        state.goals = goals;
        state.todayCalendarEvents = calendarEvents;
        state.healthLogs = healthLogs;
        state.pomodoroSessions = pomodoroSessions;
        state.countdowns = countdowns;
        state.habits = habits;
        state.habitCheckins = habitCheckins;
        state.currentGoalId = goals.isNotEmpty ? goals.first.id : null;
        break;
      }

      // Both of these write settings, and both need the rows above: the saved
      // switches mirror what the user last chose, and a streak freeze can only
      // be spent once the entries that used it are in the session.
      await journal.reopenDueMilestones();
      await _applyFeedbackPreferences(bootSettings);
      await journal.consumeStreakFreezes();
    } catch (e, st) {
      logError('initApp.content', e, st);
    } finally {
      state.contentLoaded = true;
      if (!_contentSettled.isCompleted) _contentSettled.complete();
      _notify();
    }
  }

  /// Applies the saved haptics and sound switches to their services.
  ///
  /// This used to run before the first frame. Deferred, it must not put a stale
  /// value back into SharedPreferences: a switch the user changed since boot
  /// was already written by [updateSettings], so that switch is left alone.
  Future<void> _applyFeedbackPreferences(AppSettings bootSettings) async {
    try {
      await dependencies.haptics.load();
      if (state.settings.hapticsEnabled == bootSettings.hapticsEnabled) {
        await dependencies.haptics.setEnabled(state.settings.hapticsEnabled);
      }
      await dependencies.sound.load();
      if (state.settings.soundsEnabled == bootSettings.soundsEnabled) {
        await dependencies.sound.setEnabled(state.settings.soundsEnabled);
      }
    } catch (e, st) {
      logError('initFeedback', e, st);
    }
  }

  void _scheduleStartupFollowUps() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;
      _startupBgTimer?.cancel();
      _startupBgTimer = Timer(const Duration(milliseconds: 900), () {
        if (!_disposed) initBackgroundServices();
      });
      _startupSyncTimer?.cancel();
      _startupSyncTimer = Timer(const Duration(seconds: 2), () {
        if (!_disposed) runAutoCloudSync();
      });
    });
  }

  Future<void> initBackgroundServices() async {
    // Reminders and the home widget are computed from the rows: scheduling them
    // against a half-loaded session would drop today's busy hours and clear the
    // streak-risk reminder.
    await contentSettled;
    if (_disposed) return;
    // A session restored before the rows were loaded has no goal title in its
    // floating label yet; now that they are here, republish it.
    timer.refreshFloatingTimer();
    await reminders.startBackgroundReminders();
    unawaited(checkForAppUpdate(force: false));
    unawaited(calendar.restoreSession());

    if (!capabilities.supportsHomeWidgets) return;
    try {
      await _refreshWidgets();
      final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (initialUri != null) handleWidgetUri(initialUri);
      await _widgetClickSub?.cancel();
      _widgetClickSub = HomeWidget.widgetClicked.listen((uri) {
        if (uri != null) handleWidgetUri(uri);
      });
    } catch (e, st) {
      logError('initWidgets', e, st);
    }
  }

  void handleWidgetUri(Uri uri) => reminders.handleWidgetUri(uri);

  // ---------- Simple state setters ----------

  void setTab(int index) {
    state.tabIndex = index;
    _notify();
  }

  /// Navigation from the shell's own chrome: the sidebar and the bottom bar.
  ///
  /// Re-selecting the destination that is already showing is not a no-op while
  /// a full-screen session sits on top of it. Pressing Home during a Pomodoro
  /// means "shrink this and give me the app back", so the session drops to the
  /// floating pill and keeps running. Without this the tap wrote the same tab
  /// index back, rebuilt an identical tree, and cinema mode stayed on.
  void selectDestination(int index) {
    final fullScreenSession = cinemaMode;
    if (fullScreenSession) setCinemaMode(false);
    if (state.tabIndex == index) {
      if (fullScreenSession) minimizeTimer();
      return;
    }
    setTab(index);
  }

  Future<void> _refreshWidgets() async {
    if (!capabilities.supportsHomeWidgets) return;
    try {
      await WidgetService.updateHomeWidget(
        entries: entries,
        focusMinutesToday: focusMinutesToday,
        streakDays: streakSummary.currentStreak,
        currentTask: currentTask,
        currentSubtask: currentSubtaskLabel,
        focusMinutes: settings.focusMinutes,
        startHour: settings.startHour,
        checkinIntervalHours: settings.checkinIntervalHours,
        isFocusingNow: activeTimerRunning,
        privacyLocked: settings.appLockEnabled,
      );
    } catch (e, st) {
      logError('refreshWidgets', e, st);
    }
  }

  void setTask(String task) => journal.setTask(task);

  void setGoal(String? goalId) => journal.setGoal(goalId);

  void setMilestone(String? milestoneId) => journal.setMilestone(milestoneId);

  void setCinemaMode(bool active) => timer.setCinemaMode(active);

  /// Ctrl+M and the tray row (#32): hand the toggle to the platform's
  /// mini-mode controller. Mini Mode itself is #33; this only wires the switch
  /// so the shortcut and the tray agree the day it lands.
  /// Puts the window back in the middle of the primary display (#32).
  ///
  /// It reuses the same policy that decides where a saved window opens, so
  /// resetting the position and a first launch cannot disagree.
  Future<void> resetWindowPosition() async {
    final window = dependencies.window;
    if (window is! DesktopWindowService) return;
    try {
      await window.recenter();
    } catch (e, st) {
      logError('resetWindowPosition', e, st);
    }
  }

  Future<void> toggleMiniMode() => dependencies.miniMode.toggle();

  void updateFloatingTimer({
    required bool running,
    required int remainingSec,
    required String phaseLabel,
    required String taskLabel,
  }) =>
      timer.updateFloatingTimer(
        running: running,
        remainingSec: remainingSec,
        phaseLabel: phaseLabel,
        taskLabel: taskLabel,
      );

  /// Suppresses hourly check-up notifications until [muteUntil].
  Future<void> suppressHourlyUntil(DateTime muteUntil) =>
      timer.suppressHourlyUntil(muteUntil);

  /// Starts a fresh Pomodoro set at round 1 (#171).
  Future<void> startNewSet() => timer.startNewSet();

  void minimizeTimer() => timer.minimizeTimer();

  void restoreFullTimer() => timer.restoreFullTimer();

  Future<void> claimDailyQuest(DailyQuest quest) async {
    if (!quest.completed || quest.claimed) return;
    state.claimedDailyQuestIds = {...claimedDailyQuestIds, quest.id};
    await DailyQuestService.markClaimedToday(quest.id);
    await claimBonusXp(quest.xpReward);
    dependencies.haptics.success();
    dependencies.sound.celebrate();
    showSnack('تم استلام +${quest.xpReward} XP من مهمة "${quest.title}" 🎉');
  }

  /// Opens the quick check-in from the tray. The sheet needs a context, and a
  /// tray click can arrive before the first frame has one.
  void _openCheckinFromTray() {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    openCheckinSheet(context);
  }

  /// The close-to-tray notice has been shown; do not show it again.
  Future<void> _saveCloseToTrayChoice() async {}

  /// Leaving from the tray: the window and tray are already disposed by the
  /// controller, so this only has to end the process.
  void _quitFromDesktop() {
    // The window and tray are already disposed by the shell controller; ending
    // the process is all that is left.
    exit(0);
  }

  void markUnlocked() {
    state.unlocked = true;
    _notify();
  }

  /// Locks the app again when it goes to the background or the screen turns off.
  void lockNow() {
    if (!lockActive || !unlocked) return;
    state.unlocked = false;
    _notify();
  }

  Future<void> addFocusStats(int addMinutes, bool completedPomodoro) =>
      timer.addFocusStats(addMinutes, completedPomodoro);

  Future<int> recordPomodoroSession({
    required int durationMinutes,
    String? goalId,
    String? milestoneId,
    String taskText = '',
    String? dateKey,
    bool isManual = false,
    bool hardMode = false,
    bool alreadyCountedMinutesInTodayStats = false,
    List<PomodoroSegment> segments = const [],
  }) =>
      timer.recordPomodoroSession(
        durationMinutes: durationMinutes,
        goalId: goalId,
        milestoneId: milestoneId,
        taskText: taskText,
        dateKey: dateKey,
        isManual: isManual,
        hardMode: hardMode,
        alreadyCountedMinutesInTodayStats: alreadyCountedMinutesInTodayStats,
        segments: segments,
      );

  Future<void> deletePomodoroSession(PomodoroSession session) =>
      timer.deletePomodoroSession(session);

  Future<void> reloadFromDatabase() => journal.reloadFromDatabase();

  /// Adds or edits a countdown date; false when the title or date is unusable.
  Future<bool> saveCountdown(
    Countdown? existing,
    String title,
    String date,
    String? emoji,
  ) =>
      countdown.save(existing, title, date, emoji);

  /// Tombstones a countdown so the delete reaches the other devices.
  Future<void> deleteCountdown(String id) => countdown.delete(id);

  Future<void> saveEntry(
    JournalEntry saved, {
    bool celebrateIfFirstToday = true,
  }) =>
      journal.saveEntry(saved, celebrateIfFirstToday: celebrateIfFirstToday);

  Future<void> deleteEntry(String id) => journal.deleteEntry(id);

  Future<void> syncEntryToCalendar(JournalEntry entry) =>
      calendar.syncEntryToCalendar(entry);

  Future<void> handleGoogleSignInToggle() => calendar.handleGoogleSignInToggle();

  Future<void> syncCalendarNow() => calendar.syncCalendarNow();

  void openCheckinSheet(
    BuildContext context, {
    int? hour,
    JournalEntry? existing,
    String? dateKey,
    String? prefillText,
    String? prefillGoalId,
  }) =>
      journal.openCheckinSheet(
        context,
        hour: hour,
        existing: existing,
        dateKey: dateKey,
        prefillText: prefillText,
        prefillGoalId: prefillGoalId,
      );

  // ---------- Settings & connections ----------

  Future<void> updateSettings(AppSettings updated) async {
    // The E2EE passphrase belongs to the secret store, and only
    // `changeE2eePassphrase` / `setUpE2eePassphrase` may write it. A form that
    // sent a new value through `copyWith` would store it with no consequence
    // shown, so the value the session already holds wins here.
    if (updated.e2eePassphrase != state.settings.e2eePassphrase) {
      logError(
        'updateSettings',
        'e2ee passphrase change dropped: use changeE2eePassphrase()',
        null,
      );
      updated = updated.copyWith(
        e2eePassphrase: state.settings.e2eePassphrase,
      );
    }
    final prevSettings = state.settings;
    state.settings = updated;
    // A tab can disappear two ways: the user hid it, or a feature toggle turned
    // its module off. Either way the shell must not keep it selected.
    if (BottomTabLayout.visibleIndexOf(updated, state.tabIndex) == null) {
      state.tabIndex = SaatyTab.home.index;
    }
    await dependencies.haptics.setEnabled(updated.hapticsEnabled);
    await dependencies.sound.setEnabled(updated.soundsEnabled);
    // The desktop shell reads both of these live: one decides what the close
    // button does, the other whether the app registers itself at login.
    desktopShell.setCloseToTray(updated.closeToTray);
    if (updated.miniModeStyle != dependencies.miniMode.style.name) {
      await dependencies.miniMode.setStyle(
        miniModeStyleFromKey(updated.miniModeStyle),
      );
    }
    if (capabilities.isDesktop) {
      await dependencies.startup.setEnabled(updated.launchAtStartup);
    }
    if (updated.focusMinutes != prevSettings.focusMinutes ||
        updated.shortBreakMinutes != prevSettings.shortBreakMinutes ||
        updated.longBreakMinutes != prevSettings.longBreakMinutes) {
      timer.syncPhaseLengthFromSettings(notify: false);
    }
    _notify();
    await dependencies.settings.saveSettings(updated);
    if (updated.supabaseUrl != prevSettings.supabaseUrl ||
        updated.supabaseAnonKey != prevSettings.supabaseAnonKey ||
        updated.syncUserId != prevSettings.syncUserId ||
        updated.e2eeEnabled != prevSettings.e2eeEnabled ||
        updated.e2eePassphrase != prevSettings.e2eePassphrase) {
      unawaited(timer.syncCrossDeviceConnection());
    }
    unawaited(_refreshWidgets());
    await rescheduleRemindersNow();
  }

  Future<void> claimBonusXp(int xp) => journal.claimBonusXp(xp);

  Future<void> applyAdaptivePomodoro(int focusMin, int breakMin) =>
      timer.applyAdaptivePomodoro(focusMin, breakMin);

  Future<bool> repairStreakForCurrentMonth() =>
      journal.repairStreakForCurrentMonth();

  Future<void> checkForAppUpdate({bool force = false}) async {
    if (force && !UpdateCheckService.isConfigured) {
      showSnack('الإصدار الحالي v$kCurrentAppVersion — فحص التحديثات مفعّل في النسخ الرسمية.');
      return;
    }
    final info = await UpdateCheckService.checkForUpdate(force: force);
    if (_disposed) return;
    if (info != null) {
      state.availableUpdate = info;
      _notify();
      if (force) {
        showSnack('يتوفر تحديث جديد v${info.latestVersion} 🚀');
      }
    } else if (force) {
      showSnack('أنت تستخدم أحدث إصدار من ساعتي (v$kCurrentAppVersion) ✓');
    }
  }

  Future<void> dismissUpdateBanner() async {
    final ver = availableUpdate?.latestVersion;
    state.availableUpdate = null;
    _notify();
    if (ver != null) {
      await UpdateCheckService.dismissVersion(ver);
    }
  }

  Future<void> rescheduleRemindersNow() => reminders.rescheduleRemindersNow();

  Future<int> importPendingOverlayEntries() =>
      reminders.importPendingOverlayEntries();

  Future<void> _syncStreakRiskReminder() => reminders.syncStreakRiskReminder();

  Future<void> _syncGoalDeadlineReminders() =>
      reminders.syncGoalDeadlineReminders();

  /// Wipes all local data and returns the app to a fresh session.
  Future<void> resetLocalData({
    required bool onboardingDone,
    String? keepSyncUserId,
    bool clearSession = false,
  }) =>
      sync.resetLocalData(
        onboardingDone: onboardingDone,
        keepSyncUserId: keepSyncUserId,
        clearSession: clearSession,
      );

  /// Deletes the signed-in user's cloud rows, then wipes local data.
  Future<void> resetCloudAccount() => sync.resetCloudAccount();

  Future<void> handleCloudSyncNow() => sync.handleCloudSyncNow();

  /// Called when the Clerk signed-in user changes.
  Future<void> handleClerkUserChanged(String? clerkUserId) async {
    final pendingShell = _shellBootstrapFuture;
    if (pendingShell != null && state.loading) {
      // Never write settings before _bootstrapShell() loads SharedPreferences:
      // doing so would persist default AppSettings() over saved user prefs.
      _hasPendingClerkUser = true;
      _pendingClerkUserId = clerkUserId;
      await pendingShell;
      await _flushPendingClerkUser();
      return;
    }
    await sync.handleClerkUserChanged(clerkUserId);
    unawaited(timer.syncCrossDeviceConnection());
  }

  Future<void> _flushPendingClerkUser() async {
    if (!_hasPendingClerkUser || _disposed) return;
    final uid = _pendingClerkUserId;
    _hasPendingClerkUser = false;
    _pendingClerkUserId = null;
    await sync.handleClerkUserChanged(uid);
    unawaited(timer.syncCrossDeviceConnection());
  }

  void showSnack(String msg) => showSnackBar(SnackBar(content: Text(msg)));

  void showSnackBar(SnackBar bar) {
    _snackBarSafetyTimer?.cancel();
    _snackBarSafetyTimer = null;
    final messenger = messengerKey.currentState;
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    final ctrl = messenger.showSnackBar(bar);
    // Guarantee auto-dismiss even when Windows reports accessibleNavigation=true
    // and the SnackBar carries an action (which pauses Flutter's built-in timer).
    _snackBarSafetyTimer = Timer(
      bar.duration + const Duration(milliseconds: 500),
      () {
        _snackBarSafetyTimer = null;
        if (!_disposed) ctrl.close();
      },
    );
    unawaited(
      ctrl.closed.whenComplete(() {
        _snackBarSafetyTimer?.cancel();
        _snackBarSafetyTimer = null;
      }),
    );
  }

  // ---------- Goals and health logs ----------

  Future<void> saveGoal(Goal goal) => journal.saveGoal(goal);

  Future<void> deleteGoal(String id) => journal.deleteGoal(id);

  Future<void> deleteMilestone(String goalId, String milestoneId) =>
      journal.deleteMilestone(goalId, milestoneId);

  Future<void> toggleMilestone(String goalId, String milestoneId, bool done) =>
      journal.toggleMilestone(goalId, milestoneId, done);

  Future<void> addHourToGoal(String goalId) => journal.addHourToGoal(goalId);

  Future<void> reorderMilestones(String goalId, int oldIndex, int newIndex) =>
      journal.reorderMilestones(goalId, oldIndex, newIndex);

  /// Runs bidirectional Notion sync for goals and milestones.
  Future<void> syncGoalsWithNotion() async {
    final res = await NotionService.syncGoalsAndTasksTwoWay(
      settings: state.settings,
      goals: state.goals,
    );
    if (res.ok && res.updatedGoals.isNotEmpty) {
      for (final g in res.updatedGoals) {
        await dependencies.data.upsertGoal(g);
      }
      state.goals = await dependencies.data.getAllGoals();
      _notify();
      scheduleAutoCloudSync();
    }
    showSnack(res.message);
  }

  /// Creates one subtask from a quick-add line (#104).
  Future<GoalMilestone?> quickAddTask({
    required String title,
    String? goalId,
    String? dueDate,
    String? dueTime,
    RecurrenceRule? recurrence,
    int? priority,
  }) =>
      journal.quickAddTask(
        title: title,
        goalId: goalId,
        dueDate: dueDate,
        dueTime: dueTime,
        recurrence: recurrence,
        priority: priority,
      );

  Future<void> setMilestonePriority(
    String goalId,
    String milestoneId,
    int? priority,
  ) =>
      journal.setMilestonePriority(goalId, milestoneId, priority);

  Future<void> setMilestoneRecurrence(
    String goalId,
    String milestoneId,
    RecurrenceRule? rule,
  ) =>
      journal.setMilestoneRecurrence(goalId, milestoneId, rule);

  /// Reopens the repeating subtasks whose period has arrived (#102). Called on
  /// resume: the read-time pass otherwise only runs when goals are reloaded.
  Future<int> reopenDueMilestones() => journal.reopenDueMilestones();

  void focusGoal(Goal goal) => journal.focusGoal(goal);

  Future<void> saveHealthLog(HealthLog log) => journal.saveHealthLog(log);
}
