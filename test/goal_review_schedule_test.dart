import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/models/review_schedule.dart';

Goal _goal({
  String id = 'g1',
  String? started,
  String? lastReviewed,
  int stage = 0,
  List<int> intervals = const [3, 7, 21],
  int? deletedAt,
}) =>
    Goal(
      id: id,
      title: 'محاضرة',
      category: 'دراسة',
      targetHours: 10,
      reviewIntervals: intervals,
      reviewStage: stage,
      reviewStartedDate: started,
      lastReviewedDate: lastReviewed,
      deletedAt: deletedAt,
    );

void main() {
  group('a goal carries its own review schedule (#175)', () {
    test('a goal with no start date is not scheduled and never due', () {
      final goal = _goal();
      expect(goal.hasReviewSchedule, isFalse);
      expect(goal.nextReviewDate, isNull);
      expect(goal.reviewDueOn(DateTime(2030)), isFalse);
    });

    test('the first review falls due one gap after the start day', () {
      final goal = _goal(started: '2026-12-28', intervals: const [3, 7, 21]);
      expect(goal.nextReviewDate, DateTime(2026, 12, 31));
      expect(goal.reviewDueOn(DateTime(2026, 12, 30)), isFalse);
      expect(goal.reviewDueOn(DateTime(2026, 12, 31)), isTrue);
    });

    test('doing the review moves the stage and anchors the next gap', () {
      final goal = _goal(started: '2026-12-28');
      final next = advanceReview(goal, DateTime(2026, 12, 31));
      expect(next.reviewStage, 1);
      expect(next.lastReviewedDate, '2026-12-31');
      expect(next.nextReviewDate, DateTime(2027, 1, 7)); // +7
    });

    test('after the last gap the goal stops coming back', () {
      var goal = _goal(started: '2026-12-28', intervals: const [3]);
      goal = advanceReview(goal, DateTime(2026, 12, 31));
      expect(goal.reviewSchedule.isComplete, isTrue);
      expect(goal.reviewDueOn(DateTime(2030)), isFalse);
    });

    test('an unscheduled goal keeps the default gaps if it is scheduled later',
        () {
      final goal = _goal(started: '2026-12-28', intervals: const []);
      expect(goal.reviewSchedule.intervals, defaultReviewIntervals);
    });
  });

  group('what the list asks for', () {
    test('only scheduled, unfinished, live goals, soonest first', () {
      final now = DateTime(2027, 1, 2);
      final dueOld = _goal(id: 'a', started: '2026-12-25'); // due 12-28
      final dueNew = _goal(id: 'b', started: '2026-12-31'); // due 01-03
      final notYet = _goal(id: 'c', started: '2027-01-01'); // due 01-04
      final unscheduled = _goal(id: 'd');
      final deleted = _goal(id: 'e', started: '2026-12-25', deletedAt: 1);

      final due = goalsDueForReview(
        [dueNew, notYet, unscheduled, dueOld, deleted],
        now,
      );
      expect(due.map((g) => g.id).toList(), ['a']);
      expect(
        goalsDueForReview([dueNew, dueOld], DateTime(2027, 1, 5))
            .map((g) => g.id)
            .toList(),
        ['a', 'b'],
      );
    });
  });

  group('the state survives a round trip', () {
    test('through the database row', () {
      final goal = _goal(
        started: '2026-12-28',
        lastReviewed: '2026-12-31',
        stage: 1,
        intervals: const [3, 7, 21],
      );
      final row = goal.toDbMap();
      expect(row['review_stage'], 1);
      expect(row['review_started_date'], '2026-12-28');
      final back = Goal.fromDbMap(row);
      expect(back.reviewStage, 1);
      expect(back.reviewIntervals, [3, 7, 21]);
      expect(back.lastReviewedDate, '2026-12-31');
      expect(back.nextReviewDate, DateTime(2027, 1, 7));
    });

    test('through the cloud payload', () {
      final goal = _goal(started: '2026-12-28', stage: 2);
      final back = Goal.fromDbMap(goal.toCloudJson());
      expect(back.reviewStage, 2);
      expect(back.reviewStartedDate, '2026-12-28');
      expect(back.reviewIntervals, [3, 7, 21]);
    });

    test('a row written before the feature reads as not scheduled', () {
      final back = Goal.fromDbMap({'id': 'old', 'title': 't', 'category': 'c'});
      expect(back.hasReviewSchedule, isFalse);
      expect(back.reviewIntervals, isEmpty);
      expect(back.reviewDueOn(DateTime(2030)), isFalse);
    });
  });

  group('the settings default (#175)', () {
    test('a fresh install starts at 3 / 7 / 21', () {
      expect(AppSettings().goalReviewIntervals, [3, 7, 21]);
    });

    test('the list survives a JSON round trip', () {
      final settings =
          AppSettings().copyWith(goalReviewIntervals: const [3, 5, 12, 20]);
      final back = AppSettings.fromJson(settings.toJson());
      expect(back.goalReviewIntervals, [3, 5, 12, 20]);
    });

    test('a saved list is cleaned on the way in and out', () {
      final settings = AppSettings().copyWith(
        goalReviewIntervals: const [21, 3, 0, 7, -2],
      );
      expect(settings.goalReviewIntervals, [3, 7, 21]);
      expect(
        AppSettings.fromJson(const {'goalReviewIntervals': [0]}).goalReviewIntervals,
        defaultReviewIntervals,
        reason: 'an empty result falls back rather than leaving a goal unscheduled',
      );
    });
  });

  group('a goal can be a plain goal (#175)', () {
    test('switching the schedule off takes it out of the review list', () {
      final scheduled = _goal(started: '2026-12-28');
      expect(goalsDueForReview([scheduled], DateTime(2027, 1, 5)), hasLength(1));

      final plain = scheduled.copyWith(clearReviewStartedDate: true);
      expect(plain.hasReviewSchedule, isFalse);
      expect(plain.reviewDueOn(DateTime(2027, 1, 5)), isFalse);
      expect(goalsDueForReview([plain], DateTime(2027, 1, 5)), isEmpty);
    });

    test('a cleared goal reads back as unscheduled from the row', () {
      final plain = _goal(started: '2026-12-28')
          .copyWith(clearReviewStartedDate: true);
      final back = Goal.fromDbMap(plain.toDbMap());
      expect(back.hasReviewSchedule, isFalse);
      expect(back.reviewStartedDate, isNull);
    });

    test('switching it back on starts a fresh schedule', () {
      final plain = _goal(started: '2026-12-28')
          .copyWith(clearReviewStartedDate: true);
      final again = plain.copyWith(
        reviewStartedDate: '2027-02-01',
        reviewStage: 0,
      );
      expect(again.nextReviewDate, DateTime(2027, 2, 4));
      expect(again.reviewDueOn(DateTime(2027, 2, 2)), isFalse);
    });
  });

  group('a goal can carry its own gaps (#175)', () {
    test('its own list wins over the default', () {
      final goal = _goal(
        started: '2026-12-28',
        intervals: const [3, 5, 12, 20],
      );
      expect(goal.nextReviewDate, DateTime(2026, 12, 31));
      final after = advanceReview(goal, DateTime(2026, 12, 31));
      expect(after.nextReviewDate, DateTime(2027, 1, 5)); // +5, not +7
    });

    test('changing the gaps keeps the stage and applies to what comes next', () {
      var goal = _goal(started: '2026-12-28', intervals: const [3, 7, 21]);
      goal = advanceReview(goal, DateTime(2026, 12, 31)); // stage 1, next +7
      final edited = goal.copyWith(reviewIntervals: const [2, 4, 30]);
      expect(edited.reviewStage, 1, reason: 'the stage is history, not a plan');
      expect(edited.nextReviewDate, DateTime(2027, 1, 4)); // 12-31 + 4
    });

    test('a shorter list can finish a goal that is already under way', () {
      var goal = _goal(started: '2026-12-28', intervals: const [3, 7, 21]);
      goal = advanceReview(goal, DateTime(2026, 12, 31)); // stage 1
      final edited = goal.copyWith(reviewIntervals: const [3]);
      expect(edited.reviewSchedule.isComplete, isTrue);
      expect(edited.reviewDueOn(DateTime(2030)), isFalse);
    });

    test('a goal with no list of its own follows the app default', () {
      final goal = _goal(started: '2026-12-28', intervals: const []);
      expect(goal.reviewSchedule.intervals, defaultReviewIntervals);
    });
  });
}
