import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import '../platform/platform.dart';
import 'app_session_state.dart';
import 'coordinators/journal_goals_controller.dart';
import 'coordinators/sync_coordinator.dart';
import 'coordinators/timer_session_controller.dart';
import 'session_hooks.dart';
import '../services/ai_autopilot_service.dart';
import '../services/app_log.dart';
import '../services/clerk_auth_service.dart';
import '../services/daily_quest_service.dart';
import '../services/google_calendar_sync_service.dart';
import '../services/hard_mode_service.dart';
import '../services/settings_service.dart';
import '../services/streak_service.dart';
import '../services/update_check_service.dart';
import '../services/widget_service.dart';
import '../widgets/checkin_sheet.dart';
import '../widgets/saaty_cutscene_overlay.dart';
import '../widgets/streak_celebration_dialog.dart';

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

  PlatformCapabilities get capabilities => dependencies.capabilities;
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  // Session state, exposed for the UI and read by the coordinators.
  AppSettings get settings => state.settings;
  set settings(AppSettings value) => state.settings = value;

  int get tabIndex => state.tabIndex;
  set tabIndex(int value) => state.tabIndex = value;

  bool get loading => state.loading;
  set loading(bool value) => state.loading = value;

  bool get unlocked => state.unlocked;
  set unlocked(bool value) => state.unlocked = value;

  List<JournalEntry> get entries => state.entries;
  set entries(List<JournalEntry> value) => state.entries = value;

  List<Goal> get goals => state.goals;
  set goals(List<Goal> value) => state.goals = value;

  List<HealthLog> get healthLogs => state.healthLogs;
  set healthLogs(List<HealthLog> value) => state.healthLogs = value;

  List<PomodoroSession> get pomodoroSessions => state.pomodoroSessions;
  set pomodoroSessions(List<PomodoroSession> value) =>
      state.pomodoroSessions = value;

  List<CalendarEventItem> get todayCalendarEvents => state.todayCalendarEvents;
  set todayCalendarEvents(List<CalendarEventItem> value) =>
      state.todayCalendarEvents = value;

  String get currentTask => state.currentTask;
  set currentTask(String value) => state.currentTask = value;

  String? get currentGoalId => state.currentGoalId;
  set currentGoalId(String? value) => state.currentGoalId = value;

  String? get currentMilestoneId => state.currentMilestoneId;
  set currentMilestoneId(String? value) => state.currentMilestoneId = value;

  int get focusMinutesToday => state.focusMinutesToday;
  set focusMinutesToday(int value) => state.focusMinutesToday = value;

  int get pomodorosToday => state.pomodorosToday;
  set pomodorosToday(int value) => state.pomodorosToday = value;

  bool get cinemaMode => state.cinemaMode;
  set cinemaMode(bool value) => state.cinemaMode = value;

  bool get activeTimerRunning => state.activeTimerRunning;
  set activeTimerRunning(bool value) => state.activeTimerRunning = value;

  bool get timerMinimized => state.timerMinimized;
  set timerMinimized(bool value) => state.timerMinimized = value;

  ValueNotifier<int> get floatingTimerRemainingSec =>
      state.floatingTimerRemainingSec;

  int get activeTimerRemainingSec => state.activeTimerRemainingSec;

  String get activeTimerPhaseLabel => state.activeTimerPhaseLabel;
  set activeTimerPhaseLabel(String value) => state.activeTimerPhaseLabel = value;

  String get activeTimerTaskLabel => state.activeTimerTaskLabel;
  set activeTimerTaskLabel(String value) => state.activeTimerTaskLabel = value;

  int get autoStartPomodoroSignal => state.autoStartPomodoroSignal;
  set autoStartPomodoroSignal(int value) => state.autoStartPomodoroSignal = value;

  Set<String> get claimedDailyQuestIds => state.claimedDailyQuestIds;
  set claimedDailyQuestIds(Set<String> value) =>
      state.claimedDailyQuestIds = value;

  UpdateInfo? get availableUpdate => state.availableUpdate;
  set availableUpdate(UpdateInfo? value) => state.availableUpdate = value;

  String? get lastStreakRepairMonth => state.lastStreakRepairMonth;
  set lastStreakRepairMonth(String? value) =>
      state.lastStreakRepairMonth = value;

  bool _disposed = false;

  @override
  void dispose() {
    state.dispose();
    _disposed = true;
    sync.dispose();
    super.dispose();
  }

  // ---------- Background cloud sync ----------

  bool get _canAutoSync => sync.canAutoSync;

  /// Schedules a silent cloud sync after 2 seconds.
  void scheduleAutoCloudSync() => sync.scheduleAutoCloudSync();

  Future<void> runAutoCloudSync() => sync.runAutoCloudSync();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  StreakSummary get streakSummary => state.streakSummary;

  // ---------- Journal, goals and streaks ----------

  bool get lockActive => settings.appLockEnabled && settings.pinHash.isNotEmpty;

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
      claimedDailyQuestIds = await DailyQuestService.loadClaimedToday();
      try {
        final prefs = await SharedPreferences.getInstance();
        lastStreakRepairMonth =
            prefs.getString(StreakService.lastRepairMonthPrefsKey);
      } catch (_) {}

      settings = loadedSettings;
      await dependencies.haptics.load();
      await dependencies.haptics.setEnabled(loadedSettings.hapticsEnabled);
      await dependencies.sound.load();
      await dependencies.sound.setEnabled(loadedSettings.soundsEnabled);
      entries = loadedEntries;
      goals = loadedGoals;
      todayCalendarEvents = calEvents;
      healthLogs = loadedHealthLogs;
      pomodoroSessions = loadedPomodoroSessions;
      unlocked = !(loadedSettings.appLockEnabled &&
          loadedSettings.pinHash.isNotEmpty);
      currentGoalId = loadedGoals.isNotEmpty ? loadedGoals.first.id : null;
      focusMinutesToday = stats['focusMinutes'] ?? 0;
      pomodorosToday = stats['pomodoros'] ?? 0;
      await journal.consumeStreakFreezes();
    } catch (e, st) {
      logError('initApp', e, st);
    } finally {
      loading = false;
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
    try {
      await dependencies.reminders.initialize(
        onOpenCheckin: (hour) {
          final ctx = navigatorKey.currentContext;
          if (ctx != null) openCheckinSheet(ctx, hour: hour);
        },
        onOpenRecap: () => setTab(3),
        onInlineReply: (hour, text) async {
          final auto = AiAutoPilotService.classifyText(text, <Goal>[]);
          final entry = JournalEntry(
            id: 'e_${DateTime.now().millisecondsSinceEpoch}',
            date: formatDateKey(DateTime.now()),
            hour: hour,
            text: text,
            category: auto.category,
            mood: auto.mood,
          );
          await saveEntry(entry, celebrateIfFirstToday: false);
        },
      );
      await importPendingOverlayEntries();
      await dependencies.reminders.scheduleHourlyReminders(
        settings,
        busyHours: computeBusyHours(todayCalendarEvents),
        muteUntil: DateTime.now().add(const Duration(minutes: 65)),
      );
      await _syncOverlayAlarms();
      await _syncStreakRiskReminder();
    } catch (e, st) {
      logError('initNotifications', e, st);
    }
    unawaited(checkForAppUpdate(force: false));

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

  void handleWidgetUri(Uri uri) {
    if (_disposed) return;
    if (uri.host == 'checkin') {
      final ctx = navigatorKey.currentContext;
      if (ctx != null) {
        openCheckinSheet(
          ctx,
          hour: slotStartForHour(
            DateTime.now().hour,
            settings.startHour,
            settings.checkinIntervalHours,
          ),
        );
      }
    } else if (uri.host == 'focus') {
      tabIndex = 0;
      timerMinimized = false;
      if (uri.path == '/start') {
        autoStartPomodoroSignal++;
      }
      _notify();
    }
  }

  Set<int> computeBusyHours(List<CalendarEventItem> events) {
    final set = <int>{};
    for (final ev in events) {
      for (int h = ev.startHour; h < ev.endHour; h++) {
        set.add(h);
      }
    }
    return set;
  }

  // ---------- Simple state setters ----------

  void setTab(int index) {
    tabIndex = index;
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
    claimedDailyQuestIds = {...claimedDailyQuestIds, quest.id};
    await DailyQuestService.markClaimedToday(quest.id);
    await claimBonusXp(quest.xpReward);
    dependencies.haptics.success();
    dependencies.sound.celebrate();
    showSnack('تم استلام +${quest.xpReward} XP من مهمة "${quest.title}" 🎉');
  }

  void markUnlocked() {
    unlocked = true;
    _notify();
  }

  /// Locks the app again when it goes to the background or the screen turns off.
  void lockNow() {
    if (!lockActive || !unlocked) return;
    unlocked = false;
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

  Future<void> syncEntryToCalendar(JournalEntry entry) async {
    final res =
        await GoogleCalendarSyncService.instance.syncEntryToCalendar(entry);
    if (res.ok) {
      await dependencies.data.upsertEntry(
        entry.copyWith(
          syncedToCalendar: true,
          calendarEventId: res.eventId,
        ),
      );
      entries = await dependencies.data.getAllEntries();
      _notify();
      showSnack('تمت الإضافة إلى Google Calendar ✓');
    }
  }

  void openCheckinSheet(
    BuildContext context, {
    int? hour,
    JournalEntry? existing,
    String? dateKey,
    String? prefillText,
    String? prefillGoalId,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => CheckinSheet(
        initialHour: hour ??
            slotStartForHour(
              DateTime.now().hour,
              settings.startHour,
              settings.checkinIntervalHours,
            ),
        dateKey: dateKey ?? formatDateKey(DateTime.now()),
        goals: goals,
        existingEntry: existing,
        prefillText: prefillText,
        prefillGoalId: prefillGoalId,
        onSave: (saved) => saveEntry(saved),
      ),
    );
  }

  // ---------- Settings & connections ----------

  Future<void> updateSettings(AppSettings updated) async {
    settings = updated;
    await dependencies.haptics.setEnabled(updated.hapticsEnabled);
    await dependencies.sound.setEnabled(updated.soundsEnabled);
    _notify();
    await dependencies.settings.saveSettings(updated);
    unawaited(_refreshWidgets());
    await rescheduleRemindersNow();
  }

  Future<void> claimBonusXp(int xp) async {
    await updateSettings(settings.copyWith(bonusXp: settings.bonusXp + xp));
  }

  Future<void> applyAdaptivePomodoro(int focusMin, int breakMin) async {
    await updateSettings(
      settings.copyWith(
        focusMinutes: focusMin,
        shortBreakMinutes: breakMin,
      ),
    );
    showSnack('تم تعديل البومودورو تلقائياً: $focusMin د تركيز / $breakMin د راحة ✓');
  }

  Future<void> handleGoogleSignInToggle() async {
    if (GoogleCalendarSyncService.instance.isSignedIn) {
      await GoogleCalendarSyncService.instance.signOut();
      _notify();
      showSnack('تم فصل حساب Google Calendar');
      return;
    }
    final user = await GoogleCalendarSyncService.instance.signIn();
    if (user != null) {
      await syncCalendarNow();
      showSnack('تم الربط بحساب ${user.email}');
    } else {
      showSnack(
        capabilities.isAndroid
            ? 'تعذر تسجيل الدخول — تأكد من إعداد OAuth SHA-1 في Google Cloud'
            : 'مزامنة Google Calendar غير متاحة بعد على هذا النظام',
      );
    }
    _notify();
  }

  Future<void> syncCalendarNow() async {
    try {
      final todayKey = formatDateKey(DateTime.now());
      final events = await GoogleCalendarSyncService.instance
          .fetchEventsForDate(DateTime.now());
      await dependencies.data.replaceCalendarEventsForDate(todayKey, events);
      await dependencies.reminders.scheduleHourlyReminders(
        settings,
        busyHours: computeBusyHours(events),
      );
      todayCalendarEvents = events;
      _notify();
      showSnack('تمت مزامنة ${events.length} موعد من Google Calendar');
    } catch (e, st) {
      logError('syncCalendar', e, st);
      showSnack('تعذرت مزامنة Google Calendar');
    }
  }

  Future<void> _syncStreakRiskReminder() async {
    try {
      final todayKey = formatDateKey(DateTime.now());
      final hasActivityToday = entries.any((e) => e.date == todayKey) ||
          pomodoroSessions.any((p) => p.date == todayKey);
      await dependencies.reminders.syncStreakRiskReminder(
        hasActivityToday: hasActivityToday,
        currentStreak: streakSummary.currentStreak,
        soundKey: settings.notificationSoundKey,
      );
    } catch (e, st) {
      logError('syncStreakRiskReminder', e, st);
    }
  }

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
      availableUpdate = info;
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
    availableUpdate = null;
    _notify();
    if (ver != null) {
      await UpdateCheckService.dismissVersion(ver);
    }
  }

  Future<void> _syncOverlayAlarms() async {
    if (!capabilities.supportsOverlayPermission) return;
    try {
      if (settings.overlayCheckinEnabled && settings.hourlyEnabled) {
        final ok = await HardModeService.canDrawOverlays();
        if (ok) {
          await HardModeService.scheduleOverlayCheckins(
            startHour: settings.startHour,
            endHour: settings.endHour,
            intervalHours: settings.checkinIntervalHours,
          );
          return;
        }
      }
      await HardModeService.cancelOverlayCheckins();
    } catch (e, st) {
      logError('syncOverlayAlarms', e, st);
    }
  }

  /// Imports any quick check-ins submitted via Android's native floating overlay
  /// pop-up into SQLite and refreshes widgets.
  Future<int> importPendingOverlayEntries() async {
    if (!capabilities.supportsOverlayPermission) return 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final raw = prefs.getString('saaty_pending_overlay_entries');
      if (raw == null || raw.trim().isEmpty || raw.trim() == '[]') return 0;
      final decoded = jsonDecode(raw);
      if (decoded is! List || decoded.isEmpty) {
        await prefs.remove('saaty_pending_overlay_entries');
        return 0;
      }
      int imported = 0;
      for (final item in decoded) {
        if (item is! Map) continue;
        final text = (item['text'] as String?)?.trim() ?? '';
        if (text.isEmpty) continue;
        final hour = ((item['hour'] as num?)?.toInt() ?? DateTime.now().hour).clamp(0, 23);
        final date = (item['date'] as String?)?.trim();
        final dateKey = (date != null && date.isNotEmpty) ? date : formatDateKey(DateTime.now());
        final catRaw = (item['category'] as String?)?.trim() ?? '';
        final auto = AiAutoPilotService.classifyText(text, goals);
        final entry = JournalEntry(
          id: (item['id'] as String?) ?? 'ov_${DateTime.now().millisecondsSinceEpoch}_$imported',
          date: dateKey,
          hour: hour,
          text: text,
          category: catRaw.isNotEmpty ? catRaw : auto.category,
          mood: auto.mood,
        );
        await dependencies.data.upsertEntry(entry);
        imported++;
      }
      await prefs.remove('saaty_pending_overlay_entries');
      if (imported > 0) {
        entries = await dependencies.data.getAllEntries();
        _notify();
        unawaited(_refreshWidgets());
        unawaited(_syncStreakRiskReminder());
      }
      return imported;
    } catch (e, st) {
      logError('importPendingOverlayEntries', e, st);
      return 0;
    }
  }

  Future<void> rescheduleRemindersNow() async {
    try {
      await dependencies.reminders.scheduleHourlyReminders(
        settings,
        busyHours: computeBusyHours(todayCalendarEvents),
      );
      await _syncOverlayAlarms();
      await _syncStreakRiskReminder();
    } catch (e, st) {
      logError('rescheduleReminders', e, st);
    }
  }

  /// Wipes all local data (SQLite + Saaty preferences) and returns the app
  /// to a fresh state. Clerk sign-in is kept because Clerk has its own storage.
  Future<void> resetLocalData({
    required bool onboardingDone,
    String? keepSyncUserId,
  }) async {
    try {
      await dependencies.data.clearAllData();
      await dependencies.settings.resetLocalPrefs();
    } catch (e, st) {
      logError('resetLocalData', e, st);
    }
    final uid = keepSyncUserId?.trim() ?? '';
    final fresh = AppSettings(
      syncUserId: uid.isEmpty ? SettingsService.newSyncId() : uid,
      onboardingDone: onboardingDone,
    );
    settings = fresh;
    await dependencies.settings.saveSettings(fresh);
    entries = [];
    goals = [];
    healthLogs = [];
    pomodoroSessions = [];
    todayCalendarEvents = [];
    focusMinutesToday = 0;
    pomodorosToday = 0;
    currentGoalId = null;
    currentMilestoneId = null;
    lastStreakRepairMonth = null;
    tabIndex = 0;
    cinemaMode = false;
    unlocked = true;
    _notify();
    await rescheduleRemindersNow();
    if (capabilities.supportsHomeWidgets) {
      try {
        await WidgetService.updateHomeWidget(
          entries: entries,
          focusMinutesToday: 0,
          streakDays: 0,
          currentTask: currentTask,
          startHour: settings.startHour,
          checkinIntervalHours: settings.checkinIntervalHours,
        );
      } catch (e, st) {
        logError('resetLocalDataWidget', e, st);
      }
    }
  }

  /// Deletes the signed-in user's cloud rows, then wipes local data.
  Future<void> resetCloudAccount() async {
    final res = await dependencies.cloudSync.deleteAllForUser(settings);
    if (!res.ok) {
      showSnack(res.message);
      return;
    }
    await resetLocalData(
      onboardingDone: true,
      keepSyncUserId: settings.syncUserId,
    );
    showSnack('تم إعادة ضبط الحساب بالكامل (الجهاز + السحابة)');
  }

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

  void focusGoal(Goal goal) => journal.focusGoal(goal);

  Future<void> saveHealthLog(HealthLog log) => journal.saveHealthLog(log);
}
