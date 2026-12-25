import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/goal_deadline.dart';

/// A goal deadline is a calendar date. Everything that reads one has to agree
/// on that, or the screen and the reminder disagree about whether a goal due
/// today is late (#99).
void main() {
  test('a goal due today is not passed, one due yesterday is', () {
    final noon = DateTime(2026, 12, 25, 12, 0);

    expect(isDeadlinePassed('2026-12-25', now: noon), isFalse);
    // The bug this ticket fixes: 00:01 on the deadline day used to read late.
    expect(isDeadlinePassed('2026-12-25', now: DateTime(2026, 12, 25, 0, 1)),
        isFalse);
    expect(isDeadlinePassed('2026-12-24', now: noon), isTrue);
    expect(isDeadlinePassed('2026-12-26', now: noon), isFalse);
  });

  test('no deadline, an empty one or a bad one is never passed', () {
    final noon = DateTime(2026, 12, 25, 12, 0);
    expect(isDeadlinePassed(null, now: noon), isFalse);
    expect(isDeadlinePassed('', now: noon), isFalse);
    expect(isDeadlinePassed('not-a-date', now: noon), isFalse);
  });

  test('the deadline parses to a local midnight date', () {
    expect(deadlineDate('2026-12-25'), DateTime(2026, 12, 25));
    expect(deadlineDate(null), isNull);
    expect(deadlineDate('25/12/2026'), isNull);
  });

  test('days until the deadline counts whole days, 0 today', () {
    final noon = DateTime(2026, 12, 25, 12, 0);
    expect(daysUntilDeadline('2026-12-25', now: noon), 0);
    expect(daysUntilDeadline('2026-12-28', now: noon), 3);
    expect(daysUntilDeadline('2026-12-24', now: noon), -1);
    expect(daysUntilDeadline(null, now: noon), isNull);
  });

  test('day counting survives a day that is not 24 hours long', () {
    // Egypt moves its clocks on the last Thursday of April and October; a
    // local-day difference would read 23 hours and floor to zero days.
    final beforeDst = DateTime(2027, 4, 28, 23, 30);
    final afterDst = DateTime(2027, 4, 30, 0, 30);
    expect(daysBetweenDays(beforeDst, afterDst), 2);
  });

  test('the facts carry the percent done, the hours left and the day count', () {
    final now = DateTime(2026, 12, 25, 9, 0);
    final goal = Goal(
      id: 'g1',
      title: 'مذاكرة',
      category: 'دراسة',
      targetHours: 10,
      loggedMinutes: 150,
      deadline: '2026-12-27',
    );

    final facts = goalDeadlineFacts(goal, now: now)!;
    expect(facts.goalId, 'g1');
    expect(facts.percentDone, 25);
    expect(facts.hoursLeft, 8); // 7.5 hours left, rounded up
    expect(facts.deadlineKey, '2026-12-27');
    expect(facts.daysLeft, 2);
  });

  test('finished, deleted and dateless goals have no facts', () {
    final now = DateTime(2026, 12, 25, 9, 0);
    Goal goal({
      String? deadline = '2026-12-25',
      int loggedMinutes = 60,
      int? deletedAt,
    }) =>
        Goal(
          id: 'g1',
          title: 'هدف',
          category: 'عمل',
          targetHours: 10,
          loggedMinutes: loggedMinutes,
          deadline: deadline,
          deletedAt: deletedAt,
        );

    expect(goalDeadlineFacts(goal(), now: now), isNotNull);
    expect(goalDeadlineFacts(goal(loggedMinutes: 600), now: now), isNull);
    expect(goalDeadlineFacts(goal(deadline: null), now: now), isNull);
    expect(goalDeadlineFacts(goal(deletedAt: 1), now: now), isNull);
  });

  group('the Android plan', () {
    final now = DateTime(2026, 12, 25, 8, 0);
    GoalDeadlineFacts facts({
      String id = 'g1',
      String deadline = '2026-12-25',
      int daysLeft = 0,
    }) =>
        GoalDeadlineFacts(
          goalId: id,
          title: 'هدف',
          percentDone: 50,
          hoursLeft: 5,
          deadlineKey: deadline,
          daysLeft: daysLeft,
        );

    test('schedules the deadline day when the hour is still ahead', () {
      final plan = planGoalDeadlineNotifications(
        goals: [facts()],
        hour: 9,
        leadDays: 0,
        now: now,
      );

      expect(plan, hasLength(1));
      expect(plan.single.at, DateTime(2026, 12, 25, 9));
      expect(plan.single.goalId, 'g1');
      expect(plan.single.payload, startsWith(kGoalDeadlinePayloadPrefix));
      expect(plan.single.title, contains('هدف'));
    });

    test('skips an instant that already passed', () {
      final plan = planGoalDeadlineNotifications(
        goals: [facts()],
        hour: 9,
        leadDays: 0,
        now: DateTime(2026, 12, 25, 10, 0),
      );

      expect(plan, isEmpty);
    });

    test('a lead adds a second notification with its own id', () {
      final plan = planGoalDeadlineNotifications(
        goals: [facts(deadline: '2026-12-28', daysLeft: 3)],
        hour: 9,
        leadDays: 3,
        now: now,
      );

      expect(plan, hasLength(2));
      expect(plan.map((n) => n.daysLeft), [3, 0]);
      expect(plan.first.at, DateTime(2026, 12, 25, 9));
      expect(plan.last.at, DateTime(2026, 12, 28, 9));
      expect(plan.first.id, isNot(plan.last.id));
      expect(isGoalDeadlineNotificationId(plan.first.id), isTrue);
      expect(isGoalDeadlineNotificationId(plan.last.id), isTrue);
    });

    test('ids are deterministic per goal and stay inside the reserved block',
        () {
      expect(goalDeadlineNotificationId('g1'), goalDeadlineNotificationId('g1'));
      for (final id in ['g1', 'g2', 'g_1723456789', 'x']) {
        for (final slot in [0, 1]) {
          final value = goalDeadlineNotificationId(id, slot: slot);
          expect(isGoalDeadlineNotificationId(value), isTrue);
        }
      }
      // The pomodoro and streak ids are outside the block, so the hourly
      // schedule's cancel-all pass leaves these alone.
      expect(isGoalDeadlineNotificationId(903), isFalse);
      expect(isGoalDeadlineNotificationId(1100), isFalse);
    });
  });
}
