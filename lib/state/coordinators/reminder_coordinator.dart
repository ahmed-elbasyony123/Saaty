import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../services/ai_autopilot_service.dart';
import '../../services/app_log.dart';
import '../../services/hard_mode_service.dart';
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
  });

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;
  final JournalGoalsController journal;
  final void Function(BuildContext context, {int? hour}) openCheckinSheet;
  final VoidCallback onOpenRecap;

  bool _disposed = false;

  void dispose() {
    _disposed = true;
  }

  /// Wires notification callbacks and schedules the first round of reminders.
  Future<void> startBackgroundReminders() async {
    try {
      await dependencies.reminders.initialize(
        onOpenCheckin: (hour) {
          final ctx = hooks.navigatorContext();
          if (ctx != null) openCheckinSheet(ctx, hour: hour);
        },
        onOpenRecap: onOpenRecap,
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
          await journal.saveEntry(entry, celebrateIfFirstToday: false);
        },
      );
      await importPendingOverlayEntries();
      await dependencies.reminders.scheduleHourlyReminders(
        state.settings,
        busyHours: busyHoursFor(state.todayCalendarEvents),
        muteUntil: DateTime.now().add(const Duration(minutes: 65)),
      );
      await syncOverlayAlarms();
      await syncStreakRiskReminder();
    } catch (e, st) {
      logError('initNotifications', e, st);
    }
  }

  Future<void> syncStreakRiskReminder() async {
    try {
      final todayKey = formatDateKey(DateTime.now());
      final hasActivityToday = state.entries.any((e) => e.date == todayKey) ||
          state.pomodoroSessions.any((p) => p.date == todayKey);
      await dependencies.reminders.syncStreakRiskReminder(
        hasActivityToday: hasActivityToday,
        currentStreak: state.streakSummary.currentStreak,
        soundKey: state.settings.notificationSoundKey,
      );
    } catch (e, st) {
      logError('syncStreakRiskReminder', e, st);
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
      await syncOverlayAlarms();
      await syncStreakRiskReminder();
    } catch (e, st) {
      logError('rescheduleReminders', e, st);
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
