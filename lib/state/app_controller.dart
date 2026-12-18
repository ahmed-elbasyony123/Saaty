import 'dart:async';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import '../models/app_models.dart';
import '../services/ai_autopilot_service.dart';
import '../services/app_log.dart';
import '../services/clerk_auth_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/database_service.dart';
import '../services/google_calendar_sync_service.dart';
import '../services/haptic_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../services/streak_service.dart';
import '../services/widget_service.dart';
import '../widgets/checkin_sheet.dart';
import '../widgets/streak_celebration_dialog.dart';

/// Holds all app state and actions. The UI listens to this object.
class AppController extends ChangeNotifier {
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
  List<CalendarEventItem> todayCalendarEvents = [];
  String currentTask = 'العمل على أهم مهمة اليوم';
  String? currentGoalId;
  int focusMinutesToday = 0;
  int pomodorosToday = 0;
  bool cinemaMode = false;

  bool _disposed = false;
  Timer? _autoSyncDebounce;
  bool _autoSyncing = false;
  bool _autoSyncAgain = false;

  @override
  void dispose() {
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

      settings = loadedSettings;
      await HapticService.instance.setEnabled(loadedSettings.hapticsEnabled);
      entries = loadedEntries;
      goals = loadedGoals;
      todayCalendarEvents = calEvents;
      healthLogs = loadedHealthLogs;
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
      await NotificationService.instance.scheduleHourlyReminders(
        settings,
        busyHours: computeBusyHours(todayCalendarEvents),
      );
    } catch (e, st) {
      logError('initNotifications', e, st);
    }

    try {
      final sum = StreakService.compute(
        entries: entries,
        goals: goals,
        totalPomodoros: settings.totalPomodoros,
        bonusXp: settings.bonusXp,
        streakFreezes: settings.streakFreezes,
      );
      await WidgetService.updateHomeWidget(
        entries: entries,
        focusMinutesToday: focusMinutesToday,
        streakDays: sum.currentStreak,
        currentTask: currentTask,
        startHour: settings.startHour,
        checkinIntervalHours: settings.checkinIntervalHours,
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
      setTab(0);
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

  void setTask(String task) {
    currentTask = task;
    _notify();
  }

  void setGoal(String? goalId) {
    currentGoalId = goalId;
    _notify();
  }

  void setCinemaMode(bool active) {
    if (cinemaMode == active) return;
    cinemaMode = active;
    _notify();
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
      await WidgetService.updateHomeWidget(
        entries: entries,
        focusMinutesToday: focusMinutesToday,
        startHour: settings.startHour,
        checkinIntervalHours: settings.checkinIntervalHours,
      );
    } catch (e, st) {
      logError('updateWidget', e, st);
    }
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
      await WidgetService.updateHomeWidget(
        entries: entries,
        focusMinutesToday: focusMinutesToday,
        startHour: settings.startHour,
        checkinIntervalHours: settings.checkinIntervalHours,
      );
    } catch (e, st) {
      logError('updateWidget', e, st);
    }
    _notify();
    scheduleAutoCloudSync();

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
      );
      final ctx = navigatorKey.currentContext;
      if (ctx != null) {
        showDialog(
          context: ctx,
          builder: (_) => StreakCelebrationDialog(
            streakDays: summary.currentStreak,
            xpEarned: 15,
          ),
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
    final oldHours = goals[idx].loggedHours;
    final newHours = (oldHours + delta).clamp(0, 100000);
    final target = goals[idx].targetHours;
    final justCompleted = target > 0 &&
        oldHours < target &&
        newHours >= target;
    await DatabaseService.instance.upsertGoal(
      goals[idx].copyWith(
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
      await WidgetService.updateHomeWidget(
        entries: entries,
        focusMinutesToday: focusMinutesToday,
        startHour: settings.startHour,
        checkinIntervalHours: settings.checkinIntervalHours,
      );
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
    _notify();
    await _settingsService.saveSettings(updated);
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
        'تعذر تسجيل الدخول — تأكد من إعداد OAuth SHA-1 في Google Cloud',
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

  Future<void> rescheduleRemindersNow() async {
    try {
      await NotificationService.instance.scheduleHourlyReminders(
        settings,
        busyHours: computeBusyHours(todayCalendarEvents),
      );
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
    todayCalendarEvents = [];
    focusMinutesToday = 0;
    pomodorosToday = 0;
    currentGoalId = null;
    tabIndex = 0;
    cinemaMode = false;
    unlocked = true;
    _notify();
    await rescheduleRemindersNow();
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
    if (currentGoalId == id) currentGoalId = null;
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
    final oldHours = goals[idx].loggedHours;
    final newHours = oldHours + 1;
    final target = goals[idx].targetHours;
    await DatabaseService.instance.upsertGoal(
      goals[idx].copyWith(
        loggedHours: newHours,
        lastWorkedDate: formatDateKey(DateTime.now()),
      ),
    );
    if (target > 0 && oldHours < target && newHours >= target) {
      HapticService.success();
    }
    goals = await DatabaseService.instance.getAllGoals();
    _notify();
    scheduleAutoCloudSync();
  }

  void focusGoal(Goal goal) {
    currentTask = goal.title;
    currentGoalId = goal.id;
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
