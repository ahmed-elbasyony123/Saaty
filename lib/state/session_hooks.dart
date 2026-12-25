import 'package:flutter/material.dart';
import '../models/app_models.dart';

/// Effects a coordinator needs from the session it lives in.
///
/// The facade builds one of these and hands the same instance to every
/// coordinator, so a coordinator can trigger a widget refresh, a snackbar, a
/// debounced cloud sync or a reminder reschedule without holding a reference
/// to `AppController` (and without a cycle back into it).
class SessionHooks {
  const SessionHooks({
    required this.onChanged,
    required this.refreshWidgets,
    required this.showSnack,
    required this.showSnackBar,
    required this.scheduleCloudSync,
    required this.syncStreakRiskReminder,
    this.syncGoalDeadlineReminders = _noGoalDeadlineSync,
    this.syncCrossDevice = _noCrossDeviceSync,
    this.reopenDueMilestones = _noReopenDueMilestones,
    required this.navigatorContext,
    required this.updateSettings,
    required this.rescheduleReminders,
  });

  /// Repaints listeners when session state changed.
  final void Function() onChanged;

  /// Pushes the current session state into the home widget, if supported.
  final Future<void> Function() refreshWidgets;

  /// Shows a snackbar through the app's scaffold messenger.
  final void Function(String message) showSnack;

  /// Shows a custom snackbar (used where the bar carries an undo action).
  final void Function(SnackBar snackBar) showSnackBar;

  /// Requests a debounced background cloud sync.
  final void Function() scheduleCloudSync;

  /// Re-evaluates the evening "streak at risk" reminder.
  final Future<void> Function() syncStreakRiskReminder;

  /// Re-schedules the per-goal deadline reminders after a goal changed.
  final Future<void> Function() syncGoalDeadlineReminders;

  /// Reconnects cross-device Pomodoro Realtime after auth/E2EE config changes.
  final Future<void> Function() syncCrossDevice;

  /// Reopens repeating subtasks whose next period has arrived.
  final Future<int> Function() reopenDueMilestones;

  /// Current navigator context, when a widget tree is mounted.
  final BuildContext? Function() navigatorContext;

  /// Persists new settings and applies their side effects (feedback flags,
  /// home widget, reminder reschedule).
  final Future<void> Function(AppSettings settings) updateSettings;

  /// Re-runs the reminder schedule after settings or rows changed.
  final Future<void> Function() rescheduleReminders;
}

/// Default for [SessionHooks.syncGoalDeadlineReminders] where the caller does
/// not own goal reminders (tests that only exercise another seam).
Future<void> _noGoalDeadlineSync() async {}

Future<void> _noCrossDeviceSync() async {}

Future<int> _noReopenDueMilestones() async => 0;
