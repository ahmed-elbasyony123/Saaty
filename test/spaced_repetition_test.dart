import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/spaced_repetition.dart';

void main() {
  final monday = DateTime(2026, 12, 28);

  group('the schedule walks the gaps the user set', () {
    test('a goal added today comes back after the first gap', () {
      final s = ReviewSchedule.initial(const [3, 7, 21], startedAt: monday);
      expect(s.stage, 0);
      expect(s.nextDueAt, DateTime(2026, 12, 31));
      expect(s.isDue(monday), isFalse);
      expect(s.isDue(DateTime(2026, 12, 31)), isTrue);
      expect(s.isComplete, isFalse);
    });

    test('3 / 7 / 21 means three reviews, each measured from the last', () {
      var s = ReviewSchedule.initial(const [3, 7, 21], startedAt: monday);
      expect(s.nextDueAt, DateTime(2026, 12, 31)); // +3
      expect(s.isDue(DateTime(2026, 12, 30)), isFalse);
      expect(s.isDue(DateTime(2026, 12, 31)), isTrue);

      s = s.advance(DateTime(2026, 12, 31));
      expect(s.nextDueAt, DateTime(2027, 1, 7)); // +7
      s = s.advance(DateTime(2027, 1, 7));
      expect(s.nextDueAt, DateTime(2027, 1, 28)); // +21
      s = s.advance(DateTime(2027, 1, 28));
      expect(s.isComplete, isTrue);
      expect(s.isDue(DateTime(2027, 6, 1)), isFalse);
      expect(s.nextDueAt, isNull);
    });

    test('a four-step list works the same way', () {
      var s = ReviewSchedule.initial(const [3, 5, 12, 20], startedAt: monday);
      expect(s.nextDueAt, DateTime(2026, 12, 31));
      s = s.advance(DateTime(2026, 12, 31));
      s = s.advance(DateTime(2027, 1, 5));
      s = s.advance(DateTime(2027, 1, 17));
      expect(s.isComplete, isFalse);
      expect(s.nextDueAt, DateTime(2027, 2, 6)); // +20
      s = s.advance(DateTime(2027, 2, 6));
      expect(s.isComplete, isTrue);
    });

    test('a missed review stays due and keeps its place', () {
      var s =
          ReviewSchedule.initial(const [3, 7, 21], startedAt: monday).advance(
        DateTime(2026, 12, 31),
      );
      final late = DateTime(2027, 1, 11); // a week after it was due
      expect(s.isDue(late), isTrue);
      expect(s.daysOverdue(late), 4);
      expect(s.stage, 1, reason: 'a missed review never advances by itself');
      // Doing it late still moves to the next gap, from the day it was done.
      final after = s.advance(late);
      expect(after.nextDueAt, DateTime(2027, 2, 1)); // +21 from the late review
    });

    test('days overdue is counted in whole days', () {
      final s = ReviewSchedule.initial(const [3], startedAt: monday);
      expect(s.daysOverdue(DateTime(2026, 12, 31)), 0);
      expect(s.daysOverdue(DateTime(2027, 1, 1)), 1);
      expect(s.daysOverdue(DateTime(2027, 1, 5)), 5);
    });

    test('advancing a finished schedule changes nothing', () {
      var s = ReviewSchedule.initial(const [3], startedAt: monday);
      s = s.advance(DateTime(2026, 12, 31));
      final again = s.advance(DateTime(2027, 5, 5));
      expect(again.stage, s.stage);
      expect(again.isComplete, isTrue);
    });
  });

  group('the gaps are cleaned, never rejected', () {
    test('zero, negative and silly values are dropped', () {
      expect(normalizeReviewIntervals(const [0, -3, 7, 4000, 21]), [7, 21]);
    });

    test('the list is sorted and deduplicated', () {
      expect(normalizeReviewIntervals(const [21, 3, 7, 3]), [3, 7, 21]);
    });

    test('an empty list falls back to the default, never to nothing', () {
      expect(normalizeReviewIntervals(const []), defaultReviewIntervals);
      expect(normalizeReviewIntervals(const [0, -1]), defaultReviewIntervals);
      expect(defaultReviewIntervals, [3, 7, 21]);
    });

    test('a list longer than the cap is trimmed to the cap', () {
      final long = List<int>.generate(30, (i) => i + 1);
      expect(normalizeReviewIntervals(long).length, maxReviewIntervals);
    });
  });
}
