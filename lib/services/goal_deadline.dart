import '../models/app_models.dart';
import '../models/date_keys.dart';
import 'reminder_copy.dart';

/// Goal deadlines as calendar dates, plus the one-off notifications Android
/// schedules ahead of them.
///
/// `goals.deadline` stores a `YYYY-MM-DD` key, not an instant. Parsing it with
/// `DateTime.parse` yields midnight, so comparing that against `DateTime.now()`
/// calls a goal due *today* overdue from 00:01 (#99). Everything here works on
/// whole days: a deadline is passed only once the next day starts.
///
/// **The calendar rule itself lives in `models/date_keys.dart`**, not here.
/// What "today" means, how many days apart two keys are, and why the count is
/// taken on UTC midnights all belong to that one file, so the countdown (#101)
/// and goal deadlines (#99) cannot drift into two answers. This file keeps only
/// what is specific to goals: the permissive read of a stored deadline, the
/// facts a reminder needs, and the notification plan.
///
/// Pure and plugin-free, so the goals screen, the reminder scheduler and the
/// Android scheduler all read the same date the same way.

/// Payload prefix for a goal-deadline notification: `goal_deadline:<id>:<date>`.
const String kGoalDeadlinePayloadPrefix = 'goal_deadline:';

/// The calendar key [goalKey] names, or `null` when it names no date.
///
/// A stored deadline is a `YYYY-MM-DD` key, but a full timestamp is read too so
/// a row written by an older build still resolves: the key is taken from that
/// value's own calendar date, never from its time of day.
String? _deadlineKey(String? goalKey) {
  final raw = goalKey?.trim();
  if (raw == null || raw.isEmpty) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  return dateKeyOfLocalDay(DateTime(parsed.year, parsed.month, parsed.day));
}

/// The deadline of [goalKey] as a local midnight date, or `null` when the goal
/// has no deadline or the stored key is not a date.
DateTime? deadlineDate(String? goalKey) {
  final key = _deadlineKey(goalKey);
  if (key == null) return null;
  final utc = dateKeyToUtc(key);
  if (utc == null) return null;
  return DateTime(utc.year, utc.month, utc.day);
}

/// [moment] truncated to the start of its own local day.
DateTime dayStart(DateTime moment) =>
    DateTime(moment.year, moment.month, moment.day);

/// Whole days from the day of [from] to the day of [to].
///
/// Delegates to [daysBetweenDateKeys]: both sides become calendar keys first,
/// and the count is taken on UTC midnights so a DST change (Egypt moves its
/// clocks twice a year) cannot turn "tomorrow" into "today" by making the local
/// day 23 hours long.
int daysBetweenDays(DateTime from, DateTime to) =>
    daysBetweenDateKeys(dateKeyOfLocalDay(from), dateKeyOfLocalDay(to)) ?? 0;

/// Whether the calendar date [goalKey] names is already behind the day of
/// [now].
///
/// A goal due today is **not** passed: it is due until the day ends. This is
/// the reading `goals_screen.dart` and the deadline reminder both use.
bool isDeadlinePassed(String? goalKey, {required DateTime now}) {
  final days = daysUntilDeadline(goalKey, now: now);
  return days != null && days < 0;
}

/// Days from the day of [now] to the deadline date: 0 on the deadline day,
/// negative once the date is behind us, `null` when there is no deadline.
///
/// Delegates to [daysUntilDateKey], which is the shared answer to "what is
/// today, and how far is that date from it".
int? daysUntilDeadline(String? goalKey, {required DateTime now}) {
  final key = _deadlineKey(goalKey);
  if (key == null) return null;
  return daysUntilDateKey(key, now: now);
}

/// What a goal-deadline reminder needs to say, read from the live goal list.
class GoalDeadlineFacts {
  const GoalDeadlineFacts({
    required this.goalId,
    required this.title,
    required this.percentDone,
    required this.hoursLeft,
    required this.deadlineKey,
    required this.daysLeft,
  });

  final String goalId;
  final String title;

  /// Progress toward the target, 0..100.
  final int percentDone;

  /// Whole hours still needed, rounded up; 0 when the target is already met or
  /// the goal tracks milestones instead of hours.
  final int hoursLeft;

  /// The deadline as a `yyyy-mm-dd` calendar date.
  final String deadlineKey;

  /// 0 on the deadline day, greater before it, negative after it.
  final int daysLeft;

  @override
  String toString() =>
      'GoalDeadlineFacts($goalId, $percentDone%, ${hoursLeft}h, $deadlineKey)';
}

/// The facts for [goal], or `null` when it has no deadline or is finished.
///
/// A finished goal (`progressPercent >= 100`) or a soft-deleted one never gets
/// a reminder, which is what makes the "no reminder for a completed goal" rule
/// live rather than a snapshot taken when the goal was saved.
GoalDeadlineFacts? goalDeadlineFacts(Goal goal, {required DateTime now}) {
  if (goal.isDeleted) return null;
  if (goal.progressPercent >= 100) return null;
  final deadline = deadlineDate(goal.deadline);
  if (deadline == null) return null;
  final remainingMinutes = goal.targetHours > 0
      ? (goal.targetHours * 60 - goal.totalLoggedMinutes).clamp(0, 1 << 30)
      : 0;
  return GoalDeadlineFacts(
    goalId: goal.id,
    title: goal.title,
    percentDone: goal.progressPercent.clamp(0, 100),
    hoursLeft: (remainingMinutes / 60).ceil(),
    deadlineKey: formatDateKey(deadline),
    daysLeft: daysBetweenDays(now, deadline),
  );
}

/// Every goal that should still get a deadline reminder, in list order.
List<GoalDeadlineFacts> dueGoalDeadlines(
  List<Goal> goals, {
  required DateTime now,
}) {
  final facts = <GoalDeadlineFacts>[];
  for (final goal in goals) {
    final goalFacts = goalDeadlineFacts(goal, now: now);
    if (goalFacts != null) facts.add(goalFacts);
  }
  return facts;
}

/// One notification Android schedules ahead of time for a goal deadline.
class GoalDeadlineNotification {
  const GoalDeadlineNotification({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
    required this.goalId,
    required this.daysLeft,
  });

  final int id;

  /// Local wall-clock instant the notification should arrive.
  final DateTime at;

  final String title;
  final String body;
  final String payload;
  final String goalId;
  final int daysLeft;
}

/// First id of the block reserved for per-goal deadline notifications.
const int kGoalDeadlineNotificationIdBase = 920;

/// Size of that block: two ids per goal (lead + deadline day), so 40 goals.
const int kGoalDeadlineNotificationIdCount = 80;

/// Whether [id] belongs to the goal-deadline block, so the hourly schedule's
/// cancel-all pass leaves these alone.
bool isGoalDeadlineNotificationId(int id) =>
    id >= kGoalDeadlineNotificationIdBase &&
    id < kGoalDeadlineNotificationIdBase + kGoalDeadlineNotificationIdCount;

/// Stable notification id for [goalId]'s lead (`slot` 0) or deadline-day
/// (`slot` 1) notification.
///
/// Deterministic per goal, so re-syncing replaces that goal's notification
/// instead of stacking a second one, and a deleted goal's id can be cancelled
/// even though its row is gone.
int goalDeadlineNotificationId(String goalId, {int slot = 0}) {
  final hash = goalId.hashCode & 0x7fffffff;
  final bucket = hash % (kGoalDeadlineNotificationIdCount ~/ 2);
  return kGoalDeadlineNotificationIdBase + bucket * 2 + slot.clamp(0, 1);
}

/// The goal-deadline notifications still ahead of [now], for Android to
/// schedule with the app closed.
///
/// [leadDays] 0 means the deadline day only. Anything already past is skipped:
/// a reminder that came due while the phone was off is not shown late.
List<GoalDeadlineNotification> planGoalDeadlineNotifications({
  required List<GoalDeadlineFacts> goals,
  required int hour,
  required int leadDays,
  required DateTime now,
}) {
  final h = hour.clamp(0, 23);
  final lead = leadDays.clamp(0, 30);
  final plan = <GoalDeadlineNotification>[];
  for (final goal in goals) {
    final deadline = deadlineDate(goal.deadlineKey);
    if (deadline == null) continue;
    final slots = <({DateTime at, int daysLeft})>[
      if (lead > 0)
        (
          at: DateTime(deadline.year, deadline.month, deadline.day - lead, h),
          daysLeft: lead,
        ),
      (
        at: DateTime(deadline.year, deadline.month, deadline.day, h),
        daysLeft: 0,
      ),
    ];
    for (final slot in slots) {
      if (!slot.at.isAfter(now)) continue;
      final message = goalDeadlineMessage(
        goalTitle: goal.title,
        percentDone: goal.percentDone,
        hoursLeft: goal.hoursLeft,
        daysLeft: slot.daysLeft,
      );
      plan.add(
        GoalDeadlineNotification(
          id: goalDeadlineNotificationId(
            goal.goalId,
            slot: slot.daysLeft == 0 ? 1 : 0,
          ),
          at: slot.at,
          title: message.title,
          body: message.body,
          payload:
              '$kGoalDeadlinePayloadPrefix${goal.goalId}:${formatDateKey(slot.at)}',
          goalId: goal.goalId,
          daysLeft: slot.daysLeft,
        ),
      );
    }
  }
  return plan;
}
