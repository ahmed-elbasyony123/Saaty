import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../services/ai_autopilot_service.dart';
import '../../services/app_log.dart';
import '../../services/goal_deadline.dart';
import '../../services/hard_mode_service.dart';
import '../../services/quiet_window_service.dart';
import '../../services/recap_service.dart';
import '../../services/reminder_copy.dart';
import '../../services/reminder_dedupe_store.dart';
import '../../services/reminder_runner.dart';
import '../../services/reminder_scheduler.dart';
import '../../services/reminder_toast_plan.dart';
import '../../services/streak_service.dart';
import '../app_session_state.dart';
import '../session_hooks.dart';
import 'busy_hours.dart';
import 'journal_goals_controller.dart';

/// Owns reminder scheduling: the notification callbacks, hourly check-in
/// reminders, the evening streak-risk reminder and the Android overlay alarms.
class ReminderCoordinator {
  ReminderCoordinator({
    required this.dependencies,
    required this.state,
    required this.hooks,
    required this.journal,
    required this.openCheckinSheet,
    required this.onOpenRecap,
    this.reminderRunner,
  });

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;
  final JournalGoalsController journal;
  final void Function(BuildContext context, {int? hour, String? dateKey})
  openCheckinSheet;
  final VoidCallback onOpenRecap;

  /// Injected runner, for tests that drive the tick by hand. Production builds
  /// one from the session's settings and transport.
  final ReminderRunner? reminderRunner;

  /// Device-local dedupe keys: which wall-clock slot already fired. Never
  /// synced, so a reminder shown on the phone cannot silence this PC.
  final ReminderDedupeStore _dedupeStore = const SharedPrefsReminderDedupeStore();

  ReminderRunner? _runner;

  bool _disposed = false;

  void dispose() {
    _disposed = true;
    unawaited(_runner?.stop() ?? Future<void>.value());
  }

  /// Wires notification callbacks and schedules the first round of reminders.
  Future<void> startBackgroundReminders() async {
    try {
      await dependencies.reminders.initialize(
        onOpenCheckin: (target) {
          final ctx = hooks.navigatorContext();
          if (ctx != null) {
            openCheckinSheet(ctx, hour: target.hour, dateKey: target.dateKey);
          }
        },
        onOpenRecap: onOpenRecap,
        onInlineReply: (target, text) async {
          final auto = AiAutoPilotService.classifyText(text, <Goal>[]);
          final entry = JournalEntry(
            id: 'e_${DateTime.now().millisecondsSinceEpoch}',
            date: target.dateKey,
            hour: target.hour,
            text: text,
            category: auto.category,
            mood: auto.mood,
          );
          await journal.saveEntry(entry, celebrateIfFirstToday: false);
        },
      );
      await importPendingOverlayEntries();
      await _startInProcessReminders();
      await dependencies.reminders.scheduleHourlyReminders(
        state.settings,
        busyHours: busyHoursFor(state.todayCalendarEvents),
        muteUntil: DateTime.now().add(const Duration(minutes: 65)),
      );
      await syncOverlayAlarms();
      await syncStreakRiskReminder();
      await syncGoalDeadlineReminders();
    } catch (e, st) {
      logError('initNotifications', e, st);
    }
  }

  Future<void> syncStreakRiskReminder() async {
    try {
      final todayKey = formatDateKey(DateTime.now());
      // A cancelled session is not activity: suppressing the streak-risk
      // reminder because of one would hide the day the user actually skipped
      // (#92).
      final hasActivityToday = StreakService.hasActivityOn(
        dateKey: todayKey,
        entries: state.entries,
        pomodoroSessions: state.pomodoroSessions,
        habitCheckins: state.habitCheckins,
      );
      await dependencies.reminders.syncStreakRiskReminder(
        hasActivityToday: hasActivityToday,
        currentStreak: state.streakSummary.currentStreak,
        soundKey: state.settings.notificationSoundKey,
      );
    } catch (e, st) {
      logError('syncStreakRiskReminder', e, st);
    }
  }

  /// Re-schedules the Android per-goal deadline reminders from the live goal
  /// list. Called at startup, on every reschedule and whenever a goal's
  /// deadline or progress changes, so a completed or deleted goal cannot leave
  /// a notification behind.
  Future<void> syncGoalDeadlineReminders() async {
    try {
      final settings = state.settings;
      final enabled = settings.goalDeadlineReminderEnabled;
      await dependencies.reminders.syncGoalDeadlineReminders(
        goals: enabled
            ? dueGoalDeadlines(state.goals, now: DateTime.now())
            : const <GoalDeadlineFacts>[],
        hour: settings.goalDeadlineHour,
        leadDays: settings.goalDeadlineLeadDays,
        enabled: enabled,
        soundKey: settings.notificationSoundKey,
      );
    } catch (e, st) {
      logError('syncGoalDeadlineReminders', e, st);
    }
  }

  Future<void> syncOverlayAlarms() async {
    if (!dependencies.capabilities.supportsOverlayPermission) return;
    try {
      if (state.settings.journalEnabled &&
          state.settings.overlayCheckinEnabled &&
          state.settings.hourlyEnabled) {
        final ok = await HardModeService.canDrawOverlays();
        if (ok) {
          await HardModeService.scheduleOverlayCheckins(
            startHour: state.settings.startHour,
            endHour: state.settings.endHour,
            intervalHours: state.settings.checkinIntervalHours,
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
    if (!dependencies.capabilities.supportsOverlayPermission) return 0;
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
        final hour = ((item['hour'] as num?)?.toInt() ?? DateTime.now().hour)
            .clamp(0, 23);
        final date = (item['date'] as String?)?.trim();
        final dateKey =
            (date != null && date.isNotEmpty) ? date : formatDateKey(DateTime.now());
        final catRaw = (item['category'] as String?)?.trim() ?? '';
        final auto = AiAutoPilotService.classifyText(text, state.goals);
        final entry = JournalEntry(
          id: (item['id'] as String?) ??
              'ov_${DateTime.now().millisecondsSinceEpoch}_$imported',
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
        state.entries = await dependencies.data.getAllEntries();
        hooks.onChanged();
        hooks.scheduleCloudSync();
        unawaited(hooks.refreshWidgets());
        unawaited(syncStreakRiskReminder());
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
        state.settings,
        busyHours: busyHoursFor(state.todayCalendarEvents),
      );
      await _runner?.poke();
      await syncOverlayAlarms();
      await syncStreakRiskReminder();
      await syncGoalDeadlineReminders();
    } catch (e, st) {
      logError('rescheduleReminders', e, st);
    }
  }

  /// Starts the wall-clock reminder loop on platforms whose transport cannot
  /// schedule ahead (desktop), and does nothing where the OS owns the schedule.
  Future<void> _startInProcessReminders() async {
    if (_runner != null || _disposed) return;
    final transport = dependencies.notifications;
    if (!transport.requiresInProcessScheduler) return;
    transport.attachFallback(
      tray: dependencies.tray,
      onBanner: (title, body) => hooks.showSnack('$title\n$body'),
    );
    final runner = reminderRunner ??
        ReminderRunner(
          scheduler: ReminderScheduler(),
          store: _dedupeStore,
          transport: transport,
          readInputs: _readReminderInputs,
          buildPlan: _buildReminderToastPlan,
        );
    _runner = runner;
    await runner.start();
  }

  /// Re-reads everything the scheduler needs. Called on every tick, so quiet
  /// windows, calendar busy hours, mute-until and the streak state are never a
  /// launch-time snapshot.
  Future<ReminderInputs> _readReminderInputs() async {
    final quietWindows = await QuietWindowService.instance.load();
    return ReminderInputs(
      settings: state.settings,
      busyHours: busyHoursFor(state.todayCalendarEvents),
      quietWindows: quietWindows,
      lastFiredSlotKeys: await _dedupeStore.load(),
      lastFiredGoalDeadlineKeys: await _dedupeStore.loadGoalDeadlineKeys(),
      readStreakRisk: _readStreakRisk,
      readGoalDeadlines: _readGoalDeadlines,
    );
  }

  /// Live goal deadlines: a goal finished at 08:59 must not raise a 09:00
  /// reminder, so the list is read on every tick rather than kept as a launch
  /// snapshot.
  List<GoalDeadlineFacts> _readGoalDeadlines() =>
      dueGoalDeadlines(state.goals, now: DateTime.now());

  /// Test seam: the same live inputs the in-process runner reads each tick.
  @visibleForTesting
  Future<ReminderInputs> readReminderInputs() => _readReminderInputs();

  /// Live streak state: the 9:00 PM warning must not fire after the user has
  /// logged activity, even if the app has been open since the morning.
  StreakRiskSnapshot _readStreakRisk() {
    final todayKey = formatDateKey(DateTime.now());
    final hasActivityToday = StreakService.hasActivityOn(
      dateKey: todayKey,
      entries: state.entries,
      pomodoroSessions: state.pomodoroSessions,
      habitCheckins: state.habitCheckins,
    );
    return StreakRiskSnapshot(
      currentStreak: state.streakSummary.currentStreak,
      hasActivityToday: hasActivityToday,
    );
  }

  ReminderToastPlan _buildReminderToastPlan(ReminderFire fire) {
    final settings = state.settings;
    switch (fire.kind) {
      case ReminderKind.hourlyCheckin:
        final message = pickReminderMessage(
          hour: fire.hour,
          weekday: fire.slotStart.weekday,
          interval: fire.intervalHours,
          mode: settings.reminderMode,
        );
        return buildReminderToastPlan(
          fire: fire,
          settings: settings,
          title: message.title,
          body: message.body,
        );
      case ReminderKind.eveningRecap:
        return buildReminderToastPlan(
          fire: fire,
          settings: settings,
          title: RecapService.title,
          body: RecapService.genericBody,
        );
      case ReminderKind.streakRisk:
        final message = streakRiskMessage(fire.streakDays);
        return buildReminderToastPlan(
          fire: fire,
          settings: settings,
          title: message.title,
          body: message.body,
        );
      case ReminderKind.goalDeadline:
        final message = goalDeadlineMessage(
          goalTitle: fire.goalTitle,
          percentDone: fire.goalPercentDone,
          hoursLeft: fire.goalHoursLeft,
          daysLeft: fire.goalDaysLeft,
        );
        return buildReminderToastPlan(
          fire: fire,
          settings: settings,
          title: message.title,
          body: message.body,
        );
    }
  }

  /// Routes a home-widget tap into the app: check-in sheet or focus timer.
  void handleWidgetUri(Uri uri) {
    if (_disposed) return;
    if (uri.host == 'checkin') {
      final ctx = hooks.navigatorContext();
      if (ctx != null) {
        openCheckinSheet(
          ctx,
          hour: slotStartForHour(
            DateTime.now().hour,
            state.settings.startHour,
            state.settings.checkinIntervalHours,
          ),
        );
      }
    } else if (uri.host == 'focus') {
      state.tabIndex = 0;
      state.timerMinimized = false;
      if (uri.path == '/start') {
        state.autoStartPomodoroSignal++;
      }
      hooks.onChanged();
    }
  }
}
