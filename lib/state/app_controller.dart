import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import '../platform/platform.dart';
import '../services/ai_autopilot_service.dart';
import '../services/app_log.dart';
import '../services/clerk_auth_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/daily_quest_service.dart';
import '../services/database_service.dart';
import '../services/google_calendar_sync_service.dart';
import '../services/haptic_service.dart';
import '../services/hard_mode_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../services/sound_service.dart';
import '../services/streak_service.dart';
import '../services/update_check_service.dart';
import '../services/widget_service.dart';
import '../widgets/checkin_sheet.dart';
import '../widgets/saaty_cutscene_overlay.dart';
import '../widgets/streak_celebration_dialog.dart';

/// Holds all app state and actions. The UI listens to this object.
class AppController extends ChangeNotifier {
  AppController({AppDependencies? dependencies})
      : dependencies = dependencies ?? AppDependencies.current;

  final AppDependencies dependencies;
  PlatformCapabilities get capabilities => dependencies.capabilities;
  final SettingsService _settingsService = SettingsService();
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  int tabIndex = 0;
  bool loading = true;
  bool unlocked = true;
  List<HealthLog> healthLogs = [];
  AppSettings settings = AppSettings();
  List<JournalEntry> entries = [];
  List<Goal> goals = [];
  List<PomodoroSession> pomodoroSessions = [];
  List<CalendarEventItem> todayCalendarEvents = [];
  String currentTask = 'العمل على أهم مهمة اليوم';
  String? currentGoalId;
  String? currentMilestoneId;
  int focusMinutesToday = 0;
  int pomodorosToday = 0;
  bool cinemaMode = false;
  bool activeTimerRunning = false;
  bool timerMinimized = false;
  final ValueNotifier<int> floatingTimerRemainingSec = ValueNotifier<int>(0);
  int get activeTimerRemainingSec => floatingTimerRemainingSec.value;
  String activeTimerPhaseLabel = '';
  String activeTimerTaskLabel = '';
  int autoStartPomodoroSignal = 0;
  Set<String> claimedDailyQuestIds = {};
  UpdateInfo? availableUpdate;
  String? lastStreakRepairMonth;

  bool _disposed = false;
  Timer? _autoSyncDebounce;
  bool _autoSyncing = false;
  bool _autoSyncAgain = false;

  @override
  void dispose() {
    floatingTimerRemainingSec.dispose();
    _disposed = true;
    _autoSyncDebounce?.cancel();
    super.dispose();
  }

  // ---------- Background cloud sync ----------

  bool get _canAutoSync {
    if (ClerkAuthService.isConfigured) return ClerkAuthService.instance.isSignedIn;
    return true;
  }

  /// Schedules a silent cloud sync after 2 seconds.
  void scheduleAutoCloudSync() {
    if (_disposed || !_canAutoSync) return;
    _autoSyncDebounce?.cancel();
    _autoSyncDebounce = Timer(const Duration(seconds: 2), () {
      _runAutoCloudSync();
    });
  }

  Future<void> _runAutoCloudSync() async {
    if (_disposed || !_canAutoSync) return;
    if (_autoSyncing) {
      _autoSyncAgain = true;
      return;
    }
    _autoSyncing = true;
    try {
      final res = await CloudSyncService.syncWithSupabase(settings);
      if (res.ok && !_disposed) {
        entries = await DatabaseService.instance.getAllEntries();
        goals = await DatabaseService.instance.getAllGoals();
        healthLogs = await DatabaseService.instance.getAllHealthLogs();
        settings = settings.copyWith(
          lastCloudSyncAt: DateTime.now().millisecondsSinceEpoch,
        );
        await _settingsService.saveSettings(settings);
        _notify();
      }
    } catch (e, st) {
      logError('autoCloudSync', e, st);
    } finally {
      _autoSyncing = false;
      if (_autoSyncAgain && !_disposed) {
        _autoSyncAgain = false;
        unawaited(_runAutoCloudSync());
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  StreakSummary get streakSummary => StreakService.compute(
        entries: entries,
        goals: goals,
        totalPomodoros: settings.totalPomodoros,
        bonusXp: settings.bonusXp,
        streakFreezes: settings.streakFreezes,
        pomodoroSessions: pomodoroSessions,
      );

  /// Saves the streak freezes that the last compute used to cover missed
  /// days. Called after entries change and on startup.
  Future<void> _consumeStreakFreezes() async {
    final used = streakSummary.freezesUsed;
    if (used <= 0) return;
    final left = (settings.streakFreezes - used).clamp(0, 9999);
    settings = settings.copyWith(streakFreezes: left);
    await _settingsService.saveSettings(settings);
  }

  bool get lockActive => settings.appLockEnabled && settings.pinHash.isNotEmpty;

  bool get canRepairStreakThisMonth => StreakService.canRepairStreak(
        entries: entries,
        pomodoroSessions: pomodoroSessions,
        lastRepairMonth: lastStreakRepairMonth,
      );

  List<DailyQuest> get todayDailyQuests => DailyQuestService.buildTodayQuests(
        entries: entries,
        pomodoroSessions: pomodoroSessions,
        claimedIds: claimedDailyQuestIds,
        startHour: settings.startHour,
        endHour: settings.endHour,
        checkinIntervalHours: settings.checkinIntervalHours,
      );

  String get currentSubtaskLabel {
    if (currentGoalId == null || currentMilestoneId == null) return '';
    for (final g in goals) {
      if (g.id == currentGoalId) {
        for (final m in g.milestones) {
          if (m.id == currentMilestoneId) return m.text;
        }
      }
    }
    return '';
  }

  // ---------- Startup ----------

  Future<void> init() async {
    try {
      var loadedSettings = await _settingsService.loadSettings();
      // Remove old deleted rows (tombstones) so the database stays small.
      try {
        await DatabaseService.instance.purgeOldTombstones();
      } catch (e, st) {
        logError('purgeOldTombstones', e, st);
      }
      final stats = await _settingsService.loadTodayStats();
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
        await _settingsService.saveSettings(loadedSettings);
      }

      final loadedEntries = await DatabaseService.instance.getAllEntries();
      final loadedGoals = await DatabaseService.instance.getAllGoals();
      final todayKey = formatDateKey(DateTime.now());
      final calEvents =
          await DatabaseService.instance.getCalendarEventsForDate(todayKey);
      final loadedHealthLogs =
          await DatabaseService.instance.getAllHealthLogs();
      final loadedPomodoroSessions =
          await DatabaseService.instance.getAllPomodoroSessions();
      claimedDailyQuestIds = await DailyQuestService.loadClaimedToday();
      try {
        final prefs = await SharedPreferences.getInstance();
        lastStreakRepairMonth =
            prefs.getString(StreakService.lastRepairMonthPrefsKey);
      } catch (_) {}

      settings = loadedSettings;
      await HapticService.instance.load();
      await HapticService.instance.setEnabled(loadedSettings.hapticsEnabled);
      await SoundService.instance.load();
      await SoundService.instance.setEnabled(loadedSettings.soundsEnabled);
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
      await _consumeStreakFreezes();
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
        if (!_disposed) _runAutoCloudSync();
      });
    });
  }

  Future<void> initBackgroundServices() async {
    try {
      await NotificationService.instance.initialize(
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
      await NotificationService.instance.scheduleHourlyReminders(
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

  void setTask(String task) {
    currentTask = task;
    _notify();
    unawaited(_refreshWidgets());
  }

  void setGoal(String? goalId) {
    if (currentGoalId != goalId) {
      currentGoalId = goalId;
      currentMilestoneId = null;
      if (goalId != null) {
        final match = goals.where((g) => g.id == goalId).toList();
        if (match.isNotEmpty) {
          currentTask = match.first.title;
        }
      }
    }
    _notify();
    unawaited(_refreshWidgets());
  }

  void setMilestone(String? milestoneId) {
    currentMilestoneId = milestoneId;
    _notify();
    unawaited(_refreshWidgets());
  }

  void setCinemaMode(bool active) {
    if (cinemaMode == active) return;
    cinemaMode = active;
    if (active) timerMinimized = false;
    _notify();
  }

  void updateFloatingTimer({
    required bool running,
    required int remainingSec,
    required String phaseLabel,
    required String taskLabel,
  }) {
    final prevRunning = activeTimerRunning;
    final prevMinimized = timerMinimized;
    final structuralChange = activeTimerRunning != running ||
        activeTimerPhaseLabel != phaseLabel ||
        activeTimerTaskLabel != taskLabel;
    activeTimerRunning = running;
    activeTimerPhaseLabel = phaseLabel;
    activeTimerTaskLabel = taskLabel;
    if (!running) {
      timerMinimized = false;
    }
    if (floatingTimerRemainingSec.value != remainingSec) {
      floatingTimerRemainingSec.value = remainingSec;
    }
    if (!prevRunning && running && remainingSec > 0) {
      unawaited(
        suppressHourlyUntil(
          DateTime.now().add(Duration(seconds: remainingSec + 60)),
        ),
      );
    }
    if (structuralChange || prevMinimized != timerMinimized) {
      _notify();
    }
  }

  /// Suppresses hourly check-up notifications until [muteUntil] (e.g. while
  /// the user is actively inside the app or running a Pomodoro session).
  Future<void> suppressHourlyUntil(DateTime muteUntil) async {
    await NotificationService.instance.scheduleHourlyReminders(
      settings,
      busyHours: computeBusyHours(todayCalendarEvents),
      muteUntil: muteUntil,
    );
  }

  void minimizeTimer() {
    if (!activeTimerRunning) return;
    timerMinimized = true;
    cinemaMode = false;
    _notify();
  }

  void restoreFullTimer() {
    if (!activeTimerRunning) return;
    timerMinimized = false;
    tabIndex = 0;
    cinemaMode = true;
    _notify();
  }

  Future<void> claimDailyQuest(DailyQuest quest) async {
    if (!quest.completed || quest.claimed) return;
    claimedDailyQuestIds = {...claimedDailyQuestIds, quest.id};
    await DailyQuestService.markClaimedToday(quest.id);
    await claimBonusXp(quest.xpReward);
    HapticService.success();
    SoundService.celebrate();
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

  Future<void> addFocusStats(int addMinutes, bool completedPomodoro) async {
    focusMinutesToday += addMinutes;
    if (completedPomodoro) {
      pomodorosToday += 1;
      settings = settings.copyWith(
        totalPomodoros: settings.totalPomodoros + 1,
      );
      await _settingsService.saveSettings(settings);
    }
    _notify();
    await _settingsService.saveTodayStats(focusMinutesToday, pomodorosToday);
    try {
      await _refreshWidgets();
    } catch (e, st) {
      logError('updateWidget', e, st);
    }
  }

  /// Records a completed (or manually logged) Pomodoro session, credits the
  /// elapsed minutes to the selected Goal and Subtask (Milestone), updates
  /// daily/lifetime stats, and returns the XP earned.
  Future<int> recordPomodoroSession({
    required int durationMinutes,
    String? goalId,
    String? milestoneId,
    String taskText = '',
    String? dateKey,
    bool isManual = false,
    bool hardMode = false,
    bool alreadyCountedMinutesInTodayStats = false,
  }) async {
    final safeMin = durationMinutes.clamp(1, 360);
    final effectiveHardMode = capabilities.effectiveHardMode(hardMode);
    final todayKey = formatDateKey(DateTime.now());
    final sessionDate = dateKey ?? todayKey;
    final xpEarned = isManual
        ? 0
        : StreakService.calculatePomodoroXp(
            durationMinutes: safeMin,
            hardMode: effectiveHardMode,
            currentStreak: streakSummary.currentStreak,
          );

    final session = PomodoroSession(
      id: 'p_${DateTime.now().millisecondsSinceEpoch}',
      date: sessionDate,
      startedAt: DateTime.now().millisecondsSinceEpoch,
      durationMinutes: safeMin,
      goalId: goalId,
      milestoneId: milestoneId,
      taskText: taskText.trim(),
      isManual: isManual,
      xpEarned: xpEarned,
      hardMode: effectiveHardMode,
    );
    await DatabaseService.instance.insertPomodoroSession(session);

    // Credit time to linked goal & milestone
    if (goalId != null) {
      final idx = goals.indexWhere((g) => g.id == goalId);
      if (idx >= 0) {
        final g = goals[idx];
        final oldMin = g.totalLoggedMinutes;
        final newMin = oldMin + safeMin;
        final newHours = newMin ~/ 60;
        final updatedMilestones = milestoneId == null
            ? g.milestones
            : g.milestones
                .map((m) => m.id == milestoneId
                    ? m.copyWith(spentMinutes: m.spentMinutes + safeMin)
                    : m)
                .toList();
        await DatabaseService.instance.upsertGoal(
          g.copyWith(
            loggedMinutes: newMin,
            loggedHours: newHours,
            lastWorkedDate: sessionDate,
            milestones: updatedMilestones,
          ),
        );
      }
    }

    if (sessionDate == todayKey) {
      if (!alreadyCountedMinutesInTodayStats) {
        focusMinutesToday += safeMin;
      }
      pomodorosToday += 1;
      await _settingsService.saveTodayStats(focusMinutesToday, pomodorosToday);
    }

    if (!isManual) {
      settings = settings.copyWith(
        totalPomodoros: settings.totalPomodoros + 1,
      );
      await _settingsService.saveSettings(settings);
    }

    goals = await DatabaseService.instance.getAllGoals();
    pomodoroSessions = await DatabaseService.instance.getAllPomodoroSessions();
    _notify();
    scheduleAutoCloudSync();
    unawaited(_syncStreakRiskReminder());

    try {
      await _refreshWidgets();
    } catch (e, st) {
      logError('updateWidgetAfterPomo', e, st);
    }
    return xpEarned;
  }

  Future<void> deletePomodoroSession(PomodoroSession session) async {
    await DatabaseService.instance.deletePomodoroSession(session.id);

    if (session.goalId != null) {
      final idx = goals.indexWhere((g) => g.id == session.goalId);
      if (idx >= 0) {
        final g = goals[idx];
        final newMin =
            (g.totalLoggedMinutes - session.durationMinutes).clamp(0, 6000000);
        final updatedMilestones = session.milestoneId == null
            ? g.milestones
            : g.milestones
                .map((m) => m.id == session.milestoneId
                    ? m.copyWith(
                        spentMinutes: (m.spentMinutes - session.durationMinutes)
                            .clamp(0, 6000000),
                      )
                    : m)
                .toList();
        await DatabaseService.instance.upsertGoal(
          g.copyWith(
            loggedMinutes: newMin,
            loggedHours: newMin ~/ 60,
            milestones: updatedMilestones,
          ),
        );
      }
    }

    final todayKey = formatDateKey(DateTime.now());
    if (session.date == todayKey) {
      focusMinutesToday =
          (focusMinutesToday - session.durationMinutes).clamp(0, 100000);
      pomodorosToday = (pomodorosToday - 1).clamp(0, 10000);
      await _settingsService.saveTodayStats(focusMinutesToday, pomodorosToday);
    }
    if (!session.isManual && settings.totalPomodoros > 0) {
      settings = settings.copyWith(
        totalPomodoros: (settings.totalPomodoros - 1).clamp(0, 1000000),
      );
      await _settingsService.saveSettings(settings);
    }

    goals = await DatabaseService.instance.getAllGoals();
    pomodoroSessions = await DatabaseService.instance.getAllPomodoroSessions();
    _notify();
    unawaited(_refreshWidgets());
    showSnack('تم حذف الجلسة من السجل');
  }

  Future<void> reloadFromDatabase() async {
    entries = await DatabaseService.instance.getAllEntries();
    goals = await DatabaseService.instance.getAllGoals();
    healthLogs = await DatabaseService.instance.getAllHealthLogs();
    pomodoroSessions = await DatabaseService.instance.getAllPomodoroSessions();
    claimedDailyQuestIds = await DailyQuestService.loadClaimedToday();
    _notify();
    unawaited(_refreshWidgets());
  }


  // ---------- Journal entries ----------

  Future<void> saveEntry(
    JournalEntry saved, {
    bool celebrateIfFirstToday = true,
  }) async {
    final todayKey = formatDateKey(DateTime.now());
    final hadEntryTodayBefore = entries.any((e) => e.date == todayKey);

    var entryToStore = saved;
    if (settings.autoPushToCalendar &&
        GoogleCalendarSyncService.instance.isSignedIn &&
        !saved.syncedToCalendar) {
      try {
        final pushed = await GoogleCalendarSyncService.instance
            .syncEntryToCalendar(saved);
        if (pushed.ok) {
          entryToStore = saved.copyWith(
            syncedToCalendar: true,
            calendarEventId: pushed.eventId,
          );
        }
      } catch (e, st) {
        logError('pushEntryToCalendar', e, st);
      }
    }

    await DatabaseService.instance.upsertEntry(entryToStore);

    // Only apply the change in goal hours: a new link adds one hour, a
    // removed link takes one hour, and editing the text adds nothing.
    JournalEntry? previous;
    for (final e in entries) {
      if (e.id == entryToStore.id) {
        previous = e;
        break;
      }
    }
    final oldGoalId = previous?.goalId;
    final newGoalId = entryToStore.goalId;
    if (oldGoalId != newGoalId) {
      if (oldGoalId != null) await _adjustGoalHours(oldGoalId, -1);
      if (newGoalId != null) {
        await _adjustGoalHours(newGoalId, 1, touchDate: todayKey);
      }
    }

    entries = await DatabaseService.instance.getAllEntries();
    goals = await DatabaseService.instance.getAllGoals();
    await _consumeStreakFreezes();
    try {
      await _refreshWidgets();
    } catch (e, st) {
      logError('updateWidget', e, st);
    }
    _notify();
    scheduleAutoCloudSync();
    unawaited(_syncStreakRiskReminder());

    // Celebrate the first logged hour of the day.
    if (celebrateIfFirstToday &&
        !hadEntryTodayBefore &&
        entryToStore.date == todayKey) {
      final summary = StreakService.compute(
        entries: entries,
        goals: goals,
        totalPomodoros: settings.totalPomodoros,
        bonusXp: settings.bonusXp,
        streakFreezes: settings.streakFreezes,
        pomodoroSessions: pomodoroSessions,
      );
      final ctx = navigatorKey.currentContext;
      if (ctx != null) {
        SaatyCutsceneOverlay.showStreakFlame(
          ctx,
          streakDays: summary.currentStreak,
          xpEarned: 15,
          accessoryKey: settings.mascotAccessory,
        );
      }
    }
  }

  /// Adds [delta] hours to a goal. Never drops below zero.
  Future<void> _adjustGoalHours(
    String goalId,
    int delta, {
    String? touchDate,
  }) async {
    final idx = goals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final oldMin = goals[idx].totalLoggedMinutes;
    final newMin = (oldMin + delta * 60).clamp(0, 6000000);
    final newHours = newMin ~/ 60;
    final target = goals[idx].targetHours;
    final justCompleted = target > 0 &&
        oldMin < target * 60 &&
        newMin >= target * 60;
    await DatabaseService.instance.upsertGoal(
      goals[idx].copyWith(
        loggedMinutes: newMin,
        loggedHours: newHours,
        lastWorkedDate: touchDate ?? goals[idx].lastWorkedDate,
      ),
    );
    if (justCompleted) HapticService.success();
  }

  Future<void> deleteEntry(String id) async {
    JournalEntry? removed;
    for (final e in entries) {
      if (e.id == id) {
        removed = e;
        break;
      }
    }
    await DatabaseService.instance.deleteEntry(id);
    if (removed?.goalId != null) {
      await _adjustGoalHours(removed!.goalId!, -1);
    }
    entries = await DatabaseService.instance.getAllEntries();
    goals = await DatabaseService.instance.getAllGoals();
    try {
      await _refreshWidgets();
    } catch (e, st) {
      logError('updateWidget', e, st);
    }
    await _consumeStreakFreezes();
    _notify();
    scheduleAutoCloudSync();

    final deleted = removed;
    messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: const Text('تم حذف الساعة'),
        action: deleted == null
            ? null
            : SnackBarAction(
                label: 'تراجع',
                onPressed: () {
                  final restored = JournalEntry(
                    id: deleted.id,
                    date: deleted.date,
                    hour: deleted.hour,
                    text: deleted.text,
                    category: deleted.category,
                    mood: deleted.mood,
                    goalId: deleted.goalId,
                    syncedToCalendar: deleted.syncedToCalendar,
                    calendarEventId: deleted.calendarEventId,
                  );
                  saveEntry(restored, celebrateIfFirstToday: false);
                },
              ),
      ),
    );
  }

  Future<void> syncEntryToCalendar(JournalEntry entry) async {
    final res =
        await GoogleCalendarSyncService.instance.syncEntryToCalendar(entry);
    if (res.ok) {
      await DatabaseService.instance.upsertEntry(
        entry.copyWith(
          syncedToCalendar: true,
          calendarEventId: res.eventId,
        ),
      );
      entries = await DatabaseService.instance.getAllEntries();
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
    await HapticService.instance.setEnabled(updated.hapticsEnabled);
    await SoundService.instance.setEnabled(updated.soundsEnabled);
    _notify();
    await _settingsService.saveSettings(updated);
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
      await DatabaseService.instance
          .replaceCalendarEventsForDate(todayKey, events);
      await NotificationService.instance.scheduleHourlyReminders(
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
      await NotificationService.instance.syncStreakRiskReminder(
        hasActivityToday: hasActivityToday,
        currentStreak: streakSummary.currentStreak,
        soundKey: settings.notificationSoundKey,
      );
    } catch (e, st) {
      logError('syncStreakRiskReminder', e, st);
    }
  }

  Future<bool> repairStreakForCurrentMonth() async {
    if (!canRepairStreakThisMonth) return false;
    final repairEntry = StreakService.buildRepairEntry();
    await DatabaseService.instance.upsertEntry(repairEntry);
    final monthKey = StreakService.monthKeyFor(DateTime.now());
    lastStreakRepairMonth = monthKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(StreakService.lastRepairMonthPrefsKey, monthKey);
    } catch (_) {}
    entries = await DatabaseService.instance.getAllEntries();
    _notify();
    scheduleAutoCloudSync();
    unawaited(_refreshWidgets());
    unawaited(_syncStreakRiskReminder());
    HapticService.success();
    SoundService.celebrate();
    showSnack('تم إصلاح سلسلتك بنجاح! 🔥 (إصلاح مجاني واحد شهرياً)');
    return true;
  }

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
        await DatabaseService.instance.upsertEntry(entry);
        imported++;
      }
      await prefs.remove('saaty_pending_overlay_entries');
      if (imported > 0) {
        entries = await DatabaseService.instance.getAllEntries();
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
      await NotificationService.instance.scheduleHourlyReminders(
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
      await DatabaseService.instance.clearAllData();
      await _settingsService.resetLocalPrefs();
    } catch (e, st) {
      logError('resetLocalData', e, st);
    }
    final uid = keepSyncUserId?.trim() ?? '';
    final fresh = AppSettings(
      syncUserId: uid.isEmpty ? SettingsService.newSyncId() : uid,
      onboardingDone: onboardingDone,
    );
    settings = fresh;
    await _settingsService.saveSettings(fresh);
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
    final res = await CloudSyncService.deleteAllForUser(settings);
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

  Future<void> handleCloudSyncNow() async {
    final res = await CloudSyncService.syncWithSupabase(settings);
          if (res.ok) {
        entries = await DatabaseService.instance.getAllEntries();
        goals = await DatabaseService.instance.getAllGoals();
        healthLogs = await DatabaseService.instance.getAllHealthLogs();
        settings = settings.copyWith(
        lastCloudSyncAt: DateTime.now().millisecondsSinceEpoch,
      );
      await _settingsService.saveSettings(settings);
      _notify();
    }
    showSnack(res.message);
  }

  bool _clerkWasSignedIn = false;

  /// Called when the Clerk signed-in user changes.
  /// Signed in: the Clerk user id becomes the cloud sync id, so RLS can match
  /// it to the token "sub" claim. Signed out: go back to a private local id.
  Future<void> handleClerkUserChanged(String? clerkUserId) async {
    final uid = clerkUserId?.trim() ?? '';
    if (uid.isNotEmpty) {
      _clerkWasSignedIn = true;
      if (settings.syncUserId != uid) {
        await updateSettings(settings.copyWith(syncUserId: uid));
      }
      // Signed in: pull the latest cloud data right away.
      await _runAutoCloudSync();
      return;
    }
    _autoSyncDebounce?.cancel();
    // Only replace the id when a Clerk user was signed in before.
    if (_clerkWasSignedIn) {
      _clerkWasSignedIn = false;
      await updateSettings(
        settings.copyWith(syncUserId: SettingsService.newSyncId()),
      );
    }
  }

  void showSnack(String msg) {
    messengerKey.currentState?.showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---------- Goals ----------

  Future<void> saveGoal(Goal goal) async {
    await DatabaseService.instance.upsertGoal(goal);
    goals = await DatabaseService.instance.getAllGoals();
    _notify();
    scheduleAutoCloudSync();
  }

  Future<void> deleteGoal(String id) async {
    await DatabaseService.instance.deleteGoal(id);
    goals = await DatabaseService.instance.getAllGoals();
    if (currentGoalId == id) {
      currentGoalId = null;
      currentMilestoneId = null;
    }
    _notify();
    scheduleAutoCloudSync();
  }

  Future<void> toggleMilestone(String goalId, String milestoneId, bool done) async {
    final idx = goals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final updatedMs = goals[idx]
        .milestones
        .map((m) => m.id == milestoneId ? m.copyWith(done: done) : m)
        .toList();
    await DatabaseService.instance.upsertGoal(
      goals[idx].copyWith(
        milestones: updatedMs,
        lastWorkedDate: formatDateKey(DateTime.now()),
      ),
    );
    goals = await DatabaseService.instance.getAllGoals();
    _notify();
    scheduleAutoCloudSync();
  }

  Future<void> addHourToGoal(String goalId) async {
    final idx = goals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final oldMin = goals[idx].totalLoggedMinutes;
    final newMin = oldMin + 60;
    final newHours = newMin ~/ 60;
    final target = goals[idx].targetHours;
    await DatabaseService.instance.upsertGoal(
      goals[idx].copyWith(
        loggedMinutes: newMin,
        loggedHours: newHours,
        lastWorkedDate: formatDateKey(DateTime.now()),
      ),
    );
    if (target > 0 && oldMin < target * 60 && newMin >= target * 60) {
      HapticService.success();
    }
    goals = await DatabaseService.instance.getAllGoals();
    _notify();
    scheduleAutoCloudSync();
  }

  void focusGoal(Goal goal) {
    currentTask = goal.title;
    currentGoalId = goal.id;
    currentMilestoneId = null;
    tabIndex = 0;
    _notify();
  }

  // ---------- Health logs ----------

  Future<void> saveHealthLog(HealthLog log) async {
    await DatabaseService.instance.upsertHealthLog(log);
    healthLogs = await DatabaseService.instance.getAllHealthLogs();
    _notify();
    scheduleAutoCloudSync();
  }
}
