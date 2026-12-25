import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/goal_deadline.dart';
import 'package:saaty_journal/services/quiet_window_service.dart';
import 'package:saaty_journal/services/reminder_scheduler.dart';

/// The deadline reminder is the piece that fails quietly: it decides whether a
/// goal's deadline reaches the user at all, and a mistake shows up as a
/// reminder that never arrives, one that arrives on the wrong day, or one that
/// arrives twice (#99).
void main() {
  final scheduler = ReminderScheduler();

  // The hourly check-in is off by default in these inputs so a failure is the
  // goal reminder's and not the check-in's; the cases that care about priority
  // turn the other kinds back on explicitly.
  AppSettings quiet() => AppSettings(hourlyEnabled: false, journalEnabled: false);

  GoalDeadlineFacts facts({
    String id = 'g1',
    String title = 'هدف',
    int percent = 40,
    int hoursLeft = 6,
    String deadline = '2026-12-25',
    int daysLeft = 0,
  }) =>
      GoalDeadlineFacts(
        goalId: id,
        title: title,
        percentDone: percent,
        hoursLeft: hoursLeft,
        deadlineKey: deadline,
        daysLeft: daysLeft,
      );

  ReminderInputs inputs({
    AppSettings? settings,
    List<GoalDeadlineFacts>? goals,
    Set<String> keys = const {},
    List<QuietWindow> quietWindows = const [],
    DateTime? muteUntil,
    int streak = 0,
    bool hasActivity = false,
  }) =>
      ReminderInputs(
        settings: settings ?? quiet(),
        quietWindows: quietWindows,
        muteUntil: muteUntil,
        lastFiredGoalDeadlineKeys: keys,
        readStreakRisk: () => StreakRiskSnapshot(
          currentStreak: streak,
          hasActivityToday: hasActivity,
        ),
        readGoalDeadlines: () => goals ?? [facts()],
      );

  test('fires on the deadline day at the configured hour', () {
    final decision = scheduler.evaluate(
      inputs(),
      at: DateTime(2026, 12, 25, 9, 5),
    );

    final fire = decision.fire!;
    expect(fire.kind, ReminderKind.goalDeadline);
    expect(fire.goalId, 'g1');
    expect(fire.goalTitle, 'هدف');
    expect(fire.goalPercentDone, 40);
    expect(fire.goalHoursLeft, 6);
    expect(fire.goalDaysLeft, 0);
    expect(fire.slotStart, DateTime(2026, 12, 25, 9));
    expect(fire.goalDeadlineKeyOfFire, 'g1:2026-12-25');
    expect(decision.lastFiredGoalDeadlineKeys, contains('g1:2026-12-25'));
  });

  test('the reminder hour is a setting', () {
    final decision = scheduler.evaluate(
      inputs(settings: quiet().copyWith(goalDeadlineHour: 7)),
      at: DateTime(2026, 12, 25, 7, 2),
    );

    expect(decision.fire!.slotStart, DateTime(2026, 12, 25, 7));
  });

  test('nothing fires on the day before the deadline', () {
    final decision = scheduler.evaluate(
      inputs(),
      at: DateTime(2026, 12, 24, 9, 5),
    );

    expect(decision.fire, isNull);
    expect(decision.lastFiredGoalDeadlineKeys, isEmpty);
  });

  test('a goal due today still fires after its hour has passed, inside the grace',
      () {
    // 09:30 is inside the slot's first hour, so a phone that was asleep at
    // 09:00 still gets the reminder (acceptance criterion 8).
    final inside = scheduler.evaluate(inputs(), at: DateTime(2026, 12, 25, 9, 30));
    expect(inside.fire?.kind, ReminderKind.goalDeadline);

    // Past the slot's window and past the catch-up grace, it is dropped rather
    // than shown late in the day.
    final late = scheduler.evaluate(inputs(), at: DateTime(2026, 12, 25, 11, 5));
    expect(late.fire, isNull);
    expect(late.lastFiredGoalDeadlineKeys, contains('g1:2026-12-25'));
  });

  test('a goal a day late beyond the grace does not fire', () {
    final decision = scheduler.evaluate(
      inputs(),
      at: DateTime(2026, 12, 26, 9, 5),
    );

    expect(decision.fire, isNull);
    // Yesterday's slot is stale on every evaluation, so it can never arrive
    // late; the key is consumed and then pruned because its date is behind.
    expect(decision.lastFiredGoalDeadlineKeys, isEmpty);
  });

  test('two goals due the same day both fire, one reminder per evaluation', () {
    final goals = [
      facts(id: 'g1', title: 'الأول'),
      facts(id: 'g2', title: 'الثاني'),
    ];

    final first = scheduler.evaluate(
      inputs(goals: goals),
      at: DateTime(2026, 12, 25, 9, 5),
    );
    expect(first.fire!.goalId, 'g1');
    expect(first.lastFiredGoalDeadlineKeys, contains('g1:2026-12-25'));
    // The second goal is not swallowed by the first: only the shown one is
    // consumed, and the next tick picks up the other.
    expect(
      first.lastFiredGoalDeadlineKeys,
      isNot(contains('g2:2026-12-25')),
    );

    final second = scheduler.evaluate(
      inputs(goals: goals, keys: first.lastFiredGoalDeadlineKeys),
      at: DateTime(2026, 12, 25, 9, 5, 30),
    );
    expect(second.fire!.goalId, 'g2');
    expect(second.lastFiredGoalDeadlineKeys, containsAll(<String>[
      'g1:2026-12-25',
      'g2:2026-12-25',
    ]));

    // And then nothing more that day.
    final third = scheduler.evaluate(
      inputs(goals: goals, keys: second.lastFiredGoalDeadlineKeys),
      at: DateTime(2026, 12, 25, 9, 6),
    );
    expect(third.fire, isNull);
  });

  test('a finished goal never fires', () {
    final now = DateTime(2026, 12, 25, 9, 5);
    final completed = Goal(
      id: 'g1',
      title: 'خلص',
      category: 'عمل',
      targetHours: 10,
      loggedMinutes: 600,
      deadline: '2026-12-25',
    );

    final decision = scheduler.evaluate(
      ReminderInputs(
        settings: quiet(),
        readStreakRisk: () =>
            const StreakRiskSnapshot(currentStreak: 0, hasActivityToday: false),
        readGoalDeadlines: () => dueGoalDeadlines([completed], now: now),
      ),
      at: now,
    );

    expect(decision.fire, isNull);
  });

  test('a goal with no deadline, or a deleted one, never fires', () {
    final now = DateTime(2026, 12, 25, 9, 5);
    final noDeadline = Goal(
      id: 'g1',
      title: 'بدون موعد',
      category: 'عمل',
      targetHours: 10,
    );
    final deleted = Goal(
      id: 'g2',
      title: 'محذوف',
      category: 'عمل',
      targetHours: 10,
      deadline: '2026-12-25',
      deletedAt: 1,
    );

    final decision = scheduler.evaluate(
      ReminderInputs(
        settings: quiet(),
        readStreakRisk: () =>
            const StreakRiskSnapshot(currentStreak: 0, hasActivityToday: false),
        readGoalDeadlines: () => dueGoalDeadlines([noDeadline, deleted], now: now),
      ),
      at: now,
    );

    expect(decision.fire, isNull);
  });

  test('editing the deadline moves the reminder to the new date only', () {
    final moved = facts(deadline: '2026-12-27', daysLeft: 2);
    final keys = {'g1:2026-12-25'};

    // The old date is behind us; nothing fires for it any more.
    final onOldDate = scheduler.evaluate(
      inputs(goals: [moved], keys: keys),
      at: DateTime(2026, 12, 25, 9, 5),
    );
    expect(onOldDate.fire, isNull);

    // The new date fires.
    final onNewDate = scheduler.evaluate(
      inputs(goals: [moved], keys: keys),
      at: DateTime(2026, 12, 27, 9, 5),
    );
    expect(onNewDate.fire!.goalId, 'g1');
    expect(onNewDate.lastFiredGoalDeadlineKeys, contains('g1:2026-12-27'));
  });

  test('a quiet window suppresses the goal reminder and burns its key', () {
    final decision = scheduler.evaluate(
      inputs(
        quietWindows: [
          QuietWindow(
            id: 'standup',
            name: 'اجتماع',
            startMinute: 9 * 60,
            endMinute: 10 * 60,
          ),
        ],
      ),
      at: DateTime(2026, 12, 25, 9, 5),
    );

    expect(decision.fire, isNull);
    expect(decision.lastFiredGoalDeadlineKeys, contains('g1:2026-12-25'));
  });

  test('mute-until suppresses the goal reminder without replaying it', () {
    final muted = scheduler.evaluate(
      inputs(muteUntil: DateTime(2026, 12, 25, 12, 0)),
      at: DateTime(2026, 12, 25, 9, 5),
    );
    expect(muted.fire, isNull);

    final afterMute = scheduler.evaluate(
      inputs(keys: muted.lastFiredGoalDeadlineKeys),
      at: DateTime(2026, 12, 25, 12, 30),
    );
    expect(afterMute.fire, isNull);
  });

  test('turning the reminder off stops it without touching other kinds', () {
    final decision = scheduler.evaluate(
      inputs(settings: AppSettings(goalDeadlineReminderEnabled: false)),
      at: DateTime(2026, 12, 25, 9, 5),
    );

    expect(decision.fire?.kind, isNot(ReminderKind.goalDeadline));
    expect(decision.lastFiredGoalDeadlineKeys, isEmpty);
  });

  test('the streak warning still outranks a goal deadline', () {
    final decision = scheduler.evaluate(
      inputs(
        settings: quiet().copyWith(goalDeadlineHour: 21),
        streak: 7,
      ),
      at: DateTime(2026, 12, 25, 21, 5),
    );

    expect(decision.fire!.kind, ReminderKind.streakRisk);
    // The goal reminder is not lost: it fires on the next evaluation, still
    // inside the deadline day's window.
    expect(decision.lastFiredGoalDeadlineKeys, isEmpty);
  });

  test('the lead reminder fires before the deadline day', () {
    final lead = scheduler.evaluate(
      inputs(settings: quiet().copyWith(goalDeadlineLeadDays: 3)),
      at: DateTime(2026, 12, 22, 9, 5),
    );

    final fire = lead.fire!;
    expect(fire.kind, ReminderKind.goalDeadline);
    expect(fire.goalDaysLeft, 3);
    expect(fire.slotStart, DateTime(2026, 12, 22, 9));

    // And the deadline day itself is still its own reminder.
    final onTheDay = scheduler.evaluate(
      inputs(
        settings: quiet().copyWith(goalDeadlineLeadDays: 3),
        keys: lead.lastFiredGoalDeadlineKeys,
      ),
      at: DateTime(2026, 12, 25, 9, 5),
    );
    expect(onTheDay.fire!.goalDaysLeft, 0);
  });

  test('a completed goal between two ticks stops firing', () {
    var goals = [facts()];
    final live = ReminderInputs(
      settings: quiet(),
      readStreakRisk: () =>
          const StreakRiskSnapshot(currentStreak: 0, hasActivityToday: false),
      readGoalDeadlines: () => goals,
    );

    expect(
      scheduler.evaluate(live, at: DateTime(2026, 12, 25, 9, 5)).fire?.kind,
      ReminderKind.goalDeadline,
    );

    goals = const [];
    expect(
      scheduler.evaluate(live, at: DateTime(2026, 12, 25, 9, 6)).fire,
      isNull,
    );
  });

  test('goal keys older than today are pruned from the decision', () {
    final decision = scheduler.evaluate(
      inputs(keys: {'g1:2026-12-20', 'g9:2026-12-24', 'g2:2026-12-25'}),
      at: DateTime(2026, 12, 25, 9, 5),
    );

    // Today's key stays (it is the one that fired); the older ones go.
    expect(decision.lastFiredGoalDeadlineKeys, containsAll(<String>[
      'g1:2026-12-25',
      'g2:2026-12-25',
    ]));
    expect(
      decision.lastFiredGoalDeadlineKeys,
      isNot(contains('g1:2026-12-20')),
    );
    expect(
      decision.lastFiredGoalDeadlineKeys,
      isNot(contains('g9:2026-12-24')),
    );
  });
}
