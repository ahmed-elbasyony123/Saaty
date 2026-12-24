import 'dart:async';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import '../models/app_tabs.dart';
import '../platform/platform.dart';
import 'app_session_state.dart';
import 'coordinators/busy_hours.dart';
import 'coordinators/calendar_controller.dart';
import 'coordinators/journal_goals_controller.dart';
import 'coordinators/reminder_coordinator.dart';
import 'coordinators/sync_coordinator.dart';
import 'coordinators/timer_session_controller.dart';
import 'session_hooks.dart';
import '../services/app_log.dart';
import '../services/daily_quest_service.dart';
import '../services/settings_service.dart';
import '../services/streak_service.dart';
import '../services/update_check_service.dart';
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
      showSnackBar: (bar) => messengerKey.currentState?.showSnackBar(bar),
      scheduleCloudSync: () => sync.scheduleAutoCloudSync(),
      syncStreakRiskReminder: _syncStreakRiskReminder,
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
    journal = JournalGoalsController(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
    );
    calendar = CalendarController(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
    );
    reminders = ReminderCoordinator(
      dependencies: this.dependencies,
      state: this.state,
      hooks: _hooks,
      journal: journal,
      openCheckinSheet: (context, {hour}) =>
          openCheckinSheet(context, hour: hour),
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

  /// Google Calendar connection and today's events cache.
  late final CalendarController calendar;

  /// Reminder scheduling: notifications, streak risk and overlay alarms.
  late final ReminderCoordinator reminders;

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

  List<CalendarEventItem> get todayCalendarEvents => state.todayCalendarEvents;

  String get currentTask => state.currentTask;

  String? get currentGoalId => state.currentGoalId;

  String? get currentMilestoneId => state.currentMilestoneId;

  int get focusMinutesToday => state.focusMinutesToday;

  int get pomodorosToday => state.pomodorosToday;

  bool get cinemaMode => state.cinemaMode;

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

  @override
  void dispose() {
    _disposed = true;
    sync.dispose();
    reminders.dispose();
    state.dispose();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  StreakSummary get streakSummary => state.streakSummary;

  bool get lockActive => settings.appLockEnabled && settings.pinHash.isNotEmpty;

  // ---------- Background cloud sync ----------

  /// Schedules a silent cloud sync after 2 seconds.
  void scheduleAutoCloudSync() => sync.scheduleAutoCloudSync();

  Future<void> runAutoCloudSync() => sync.runAutoCloudSync();

  // ---------- Journal, goals and streaks ----------

  bool get canRepairStreakThisMonth => journal.canRepairStreakThisMonth;

  List<DailyQuest> get todayDailyQuests => journal.todayDailyQuests;

  String get currentSubtaskLabel => journal.currentSubtaskLabel;

  // ---------- Startup ----------

  Future<void> init() async {
    try {
      var loadedSettings = await dependencies.settings.loadSettings();
      // Remove old deleted rows (tombstones) so the database stays small.
      try {
        await dependencies.data.purgeOldTombstones();
      } catch (e, st) {
        logError('purgeOldTombstones', e, st);
      }
      final stats = await dependencies.settings.loadTodayStats();
      // One-time move of old pomodoros into the lifetime counter.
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

      final loadedEntries = await dependencies.data.getAllEntries();
      final loadedGoals = await dependencies.data.getAllGoals();
      final todayKey = formatDateKey(DateTime.now());
      final calEvents =
          await dependencies.data.getCalendarEventsForDate(todayKey);
      final loadedHealthLogs =
          await dependencies.data.getAllHealthLogs();
      final loadedPomodoroSessions =
          await dependencies.data.getAllPomodoroSessions();
      state.claimedDailyQuestIds = await DailyQuestService.loadClaimedToday();
      try {
        final prefs = await SharedPreferences.getInstance();
        state.lastStreakRepairMonth =
            prefs.getString(StreakService.lastRepairMonthPrefsKey);
      } catch (_) {}

      state.settings = loadedSettings;
      await dependencies.haptics.load();
      await dependencies.haptics.setEnabled(loadedSettings.hapticsEnabled);
      await dependencies.sound.load();
      await dependencies.sound.setEnabled(loadedSettings.soundsEnabled);
      state.entries = loadedEntries;
      state.goals = loadedGoals;
      state.todayCalendarEvents = calEvents;
      state.healthLogs = loadedHealthLogs;
      state.pomodoroSessions = loadedPomodoroSessions;
      state.unlocked = !(loadedSettings.appLockEnabled &&
          loadedSettings.pinHash.isNotEmpty);
      state.currentGoalId = loadedGoals.isNotEmpty ? loadedGoals.first.id : null;
      state.focusMinutesToday = stats['focusMinutes'] ?? 0;
      state.pomodorosToday = stats['pomodoros'] ?? 0;
      await journal.consumeStreakFreezes();
    } catch (e, st) {
      logError('initApp', e, st);
    } finally {
      state.loading = false;
      _notify();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (!_disposed) initBackgroundServices();
      });
      Future.delayed(const Duration(seconds: 2), () {
        if (!_disposed) runAutoCloudSync();
      });
    });
  }

  Future<void> initBackgroundServices() async {
    await reminders.startBackgroundReminders();
    unawaited(checkForAppUpdate(force: false));
    unawaited(calendar.restoreSession());

    if (!capabilities.supportsHomeWidgets) return;
    try {
      final sum = StreakService.compute(
        entries: entries,
        goals: goals,
        totalPomodoros: settings.totalPomodoros,
        bonusXp: settings.bonusXp,
        streakFreezes: settings.streakFreezes,
        pomodoroSessions: pomodoroSessions,
      );
      await WidgetService.updateHomeWidget(
        entries: entries,
        focusMinutesToday: focusMinutesToday,
        streakDays: sum.currentStreak,
        currentTask: currentTask,
        currentSubtask: currentSubtaskLabel,
        focusMinutes: settings.focusMinutes,
        startHour: settings.startHour,
        checkinIntervalHours: settings.checkinIntervalHours,
        isFocusingNow: activeTimerRunning,
      );
      final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (initialUri != null) handleWidgetUri(initialUri);
      HomeWidget.widgetClicked.listen((uri) {
        if (uri != null) handleWidgetUri(uri);
      });
    } catch (e, st) {
      logError('initWidgets', e, st);
    }
  }

  void handleWidgetUri(Uri uri) => reminders.handleWidgetUri(uri);

  Set<int> computeBusyHours(List<CalendarEventItem> events) =>
      busyHoursFor(events);

  // ---------- Simple state setters ----------

  void setTab(int index) {
    state.tabIndex = index;
    _notify();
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
      );
    } catch (e, st) {
      logError('refreshWidgets', e, st);
    }
  }

  void setTask(String task) => journal.setTask(task);

  void setGoal(String? goalId) => journal.setGoal(goalId);

  void setMilestone(String? milestoneId) => journal.setMilestone(milestoneId);

  void setCinemaMode(bool active) => timer.setCinemaMode(active);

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
    state.settings = updated;
    // A tab can disappear two ways: the user hid it, or a feature toggle turned
    // its module off. Either way the shell must not keep it selected.
    if (BottomTabLayout.visibleIndexOf(updated, state.tabIndex) == null) {
      state.tabIndex = SaatyTab.home.index;
    }
    await dependencies.haptics.setEnabled(updated.hapticsEnabled);
    await dependencies.sound.setEnabled(updated.soundsEnabled);
    _notify();
    await dependencies.settings.saveSettings(updated);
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

  /// Wipes all local data and returns the app to a fresh session.
  Future<void> resetLocalData({
    required bool onboardingDone,
    String? keepSyncUserId,
  }) =>
      sync.resetLocalData(
        onboardingDone: onboardingDone,
        keepSyncUserId: keepSyncUserId,
      );

  /// Deletes the signed-in user's cloud rows, then wipes local data.
  Future<void> resetCloudAccount() => sync.resetCloudAccount();

  Future<void> handleCloudSyncNow() => sync.handleCloudSyncNow();

  /// Called when the Clerk signed-in user changes.
  Future<void> handleClerkUserChanged(String? clerkUserId) =>
      sync.handleClerkUserChanged(clerkUserId);

  void showSnack(String msg) {
    messengerKey.currentState?.showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---------- Goals and health logs ----------

  Future<void> saveGoal(Goal goal) => journal.saveGoal(goal);

  Future<void> deleteGoal(String id) => journal.deleteGoal(id);

  Future<void> toggleMilestone(String goalId, String milestoneId, bool done) =>
      journal.toggleMilestone(goalId, milestoneId, done);

  Future<void> addHourToGoal(String goalId) => journal.addHourToGoal(goalId);

  Future<void> reorderMilestones(String goalId, int oldIndex, int newIndex) =>
      journal.reorderMilestones(goalId, oldIndex, newIndex);

  void focusGoal(Goal goal) => journal.focusGoal(goal);

  Future<void> saveHealthLog(HealthLog log) => journal.saveHealthLog(log);
}
