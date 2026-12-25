import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/models/date_keys.dart';

/// Calendar-day arithmetic for the countdown (#101).
///
/// Every case here is about calendar days, not elapsed hours: the two dates
/// either side of an Africa/Cairo DST change are still one day apart.
void main() {
  group('daysUntilDateKey', () {
    final now = DateTime(2026, 12, 25, 12, 0);

    test('today is zero, tomorrow is one, yesterday is minus one', () {
      expect(daysUntilDateKey('2026-12-25', now: now), 0);
      expect(daysUntilDateKey('2026-12-26', now: now), 1);
      expect(daysUntilDateKey('2026-12-24', now: now), -1);
    });

    test('a countdown does not flip to passed one minute into its own day', () {
      final justAfterMidnight = DateTime(2026, 12, 25, 0, 1);
      final lateThatNight = DateTime(2026, 12, 25, 23, 59);
      expect(daysUntilDateKey('2026-12-25', now: justAfterMidnight), 0);
      expect(daysUntilDateKey('2026-12-25', now: lateThatNight), 0);
    });
  });

  group('daysBetweenDateKeys', () {
    test('a span across the 2026 Africa/Cairo DST start is two days', () {
      // Egypt starts DST on the last Friday of April: 2026-04-24.
      expect(daysBetweenDateKeys('2026-04-24', '2026-04-26'), 2);
      expect(daysBetweenDateKeys('2026-04-23', '2026-04-25'), 2);
    });

    test('a span across the 2026 Africa/Cairo DST end is three days', () {
      // and ends on the last Thursday of October: 2026-10-29.
      expect(daysBetweenDateKeys('2026-10-29', '2026-11-01'), 3);
      expect(daysBetweenDateKeys('2026-10-28', '2026-10-31'), 3);
    });

    test('the two DST midnights are exactly 24 hours apart in UTC', () {
      final beforeDst = dateKeyToUtc('2026-04-24')!;
      final afterDst = dateKeyToUtc('2026-04-25')!;
      expect(beforeDst.isUtc, isTrue);
      expect(afterDst.difference(beforeDst), const Duration(hours: 24));
    });

    test('a span across a month end is one day', () {
      expect(daysBetweenDateKeys('2026-01-31', '2026-02-01'), 1);
      expect(daysBetweenDateKeys('2026-12-31', '2027-01-01'), 1);
    });

    test('a span across 29 February 2028 counts the leap day', () {
      expect(daysBetweenDateKeys('2028-02-28', '2028-03-01'), 2);
      expect(daysBetweenDateKeys('2028-02-29', '2028-03-01'), 1);
    });

    test('a date far in the future still counts exactly', () {
      // Four years, one of them a leap year.
      expect(daysBetweenDateKeys('2026-12-25', '2030-12-25'), 1461);
    });

    test('a malformed key returns null rather than a number', () {
      expect(daysBetweenDateKeys('2026-02-30', '2026-03-01'), isNull);
      expect(daysBetweenDateKeys('2027-02-29', '2027-03-01'), isNull);
      expect(daysBetweenDateKeys('25/12/2026', '2026-12-26'), isNull);
      expect(daysBetweenDateKeys('', '2026-12-26'), isNull);
      expect(daysBetweenDateKeys(null, '2026-12-26'), isNull);
      expect(dateKeyToUtc('2026-13-01'), isNull);
      expect(dateKeyToUtc('2026-1-1'), isNull);
    });

    test('a countdown with a bad key has no wording instead of a wrong one', () {
      final broken = Countdown(id: 'c1', title: 'امتحان', date: '2026-02-30');
      expect(broken.daysLeft(), isNull);
      expect(broken.wording(), isNull);
    });
  });
}
