import '../models/app_models.dart';
import '../services/goal_deadline.dart';
import '../services/notification_service.dart';

/// Scheduling seam for reminders and notification callbacks.
abstract class ReminderGateway {
  Future<void> initialize({
    void Function(CheckinTarget target)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(CheckinTarget target, String replyText)? onInlineReply,
  });

  Future<void> scheduleHourlyReminders(
    AppSettings settings, {
    Set<int> busyHours,
    DateTime? muteUntil,
  });

  Future<void> syncStreakRiskReminder({
    required bool hasActivityToday,
    required int currentStreak,
    String soundKey,
  });

  /// Cancels and re-schedules the one-off per-goal deadline notifications.
  Future<void> syncGoalDeadlineReminders({
    required List<GoalDeadlineFacts> goals,
    required int hour,
    required int leadDays,
    required bool enabled,
    String soundKey,
  });
}

/// Production gateway backed by [NotificationService].
class SystemReminderGateway implements ReminderGateway {
  const SystemReminderGateway();

  @override
  Future<void> initialize({
    void Function(CheckinTarget target)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(CheckinTarget target, String replyText)? onInlineReply,
  }) =>
      NotificationService.instance.initialize(
        onOpenCheckin: onOpenCheckin,
        onOpenRecap: onOpenRecap,
        onInlineReply: onInlineReply,
      );

  @override
  Future<void> scheduleHourlyReminders(
    AppSettings settings, {
    Set<int> busyHours = const {},
    DateTime? muteUntil,
  }) =>
      NotificationService.instance.scheduleHourlyReminders(
        settings,
        busyHours: busyHours,
        muteUntil: muteUntil,
      );

  @override
  Future<void> syncStreakRiskReminder({
    required bool hasActivityToday,
    required int currentStreak,
    String soundKey = 'saaty_bell',
  }) =>
      NotificationService.instance.syncStreakRiskReminder(
        hasActivityToday: hasActivityToday,
        currentStreak: currentStreak,
        soundKey: soundKey,
      );

  @override
  Future<void> syncGoalDeadlineReminders({
    required List<GoalDeadlineFacts> goals,
    required int hour,
    required int leadDays,
    required bool enabled,
    String soundKey = 'saaty_bell',
  }) =>
      NotificationService.instance.syncGoalDeadlineReminders(
        goals: goals,
        hour: hour,
        leadDays: leadDays,
        enabled: enabled,
        soundKey: soundKey,
      );
}

/// Reminder gateway that records calls instead of touching the OS.
class RecordingReminderGateway implements ReminderGateway {
  int initializeCount = 0;
  int scheduleCount = 0;
  int streakRiskCount = 0;
  int goalDeadlineCount = 0;
  List<GoalDeadlineFacts> lastGoalDeadlines = const [];
  int? lastGoalDeadlineHour;
  bool? lastGoalDeadlineEnabled;
  Set<int> lastBusyHours = const {};
  DateTime? lastMuteUntil;
  bool? lastHasActivityToday;

  @override
  Future<void> initialize({
    void Function(CheckinTarget target)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(CheckinTarget target, String replyText)? onInlineReply,
  }) async {
    initializeCount++;
  }

  @override
  Future<void> scheduleHourlyReminders(
    AppSettings settings, {
    Set<int> busyHours = const {},
    DateTime? muteUntil,
  }) async {
    scheduleCount++;
    lastBusyHours = busyHours;
    lastMuteUntil = muteUntil;
  }

  @override
  Future<void> syncStreakRiskReminder({
    required bool hasActivityToday,
    required int currentStreak,
    String soundKey = 'saaty_bell',
  }) async {
    streakRiskCount++;
    lastHasActivityToday = hasActivityToday;
  }

  @override
  Future<void> syncGoalDeadlineReminders({
    required List<GoalDeadlineFacts> goals,
    required int hour,
    required int leadDays,
    required bool enabled,
    String soundKey = 'saaty_bell',
  }) async {
    goalDeadlineCount++;
    lastGoalDeadlines = goals;
    lastGoalDeadlineHour = hour;
    lastGoalDeadlineEnabled = enabled;
  }
}
