import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/recurrence_service.dart';

/// Recurrence is date arithmetic on local date keys (#102): no clock, no timer,
/// no background service. These are table-driven on purpose — a repeat rule is
/// a lookup, and every case here is a date a user could actually hit.
void main() {
  group('nextDue', () {
    test('daily comes back the next day', () {
      expect(RecurrenceService.nextDue(RecurrenceRule.daily, '2026-12-25'),
          '2026-12-26');
      // Across a month end, and across a year end.
      expect(RecurrenceService.nextDue(RecurrenceRule.daily, '2026-12-31'),
          '2027-01-01');
    });

    test('weekly on one weekday', () {
      // 2026-12-25 is a Friday.
      expect(DateTime(2026, 12, 25).weekday, DateTime.friday);
      final fridays = RecurrenceRule.weekly([5]);
      expect(RecurrenceService.nextDue(fridays, '2026-12-25'), '2027-01-01');
      expect(RecurrenceService.nextDue(fridays, '2026-12-26'), '2027-01-01');
    });

    test('weekly on several weekdays picks the nearest one after the date', () {
      // Monday and Thursday (ISO 1 and 4), completed on a Friday.
      final rule = RecurrenceRule.weekly([1, 4]);
      expect(RecurrenceService.nextDue(rule, '2026-12-25'), '2026-12-28');
      // Completed on a Monday: the next one is that Thursday.
      expect(RecurrenceService.nextDue(rule, '2026-12-28'), '2026-12-31');
    });

    test('every N days is anchored on the completion date', () {
      final everyThree = RecurrenceRule.everyNDays(3);
      expect(RecurrenceService.nextDue(everyThree, '2026-12-25'), '2026-12-28');
      expect(RecurrenceService.nextDue(everyThree, '2026-12-28'), '2026-12-31');
    });

    test('monthly on a day of month', () {
      expect(RecurrenceService.nextDue(RecurrenceRule.monthly(1), '2026-12-25'),
          '2027-01-01');
      expect(RecurrenceService.nextDue(RecurrenceRule.monthly(15), '2026-12-15'),
          '2027-01-15');
      expect(RecurrenceService.nextDue(RecurrenceRule.monthly(31), '2026-12-25'),
          '2026-12-31');
    });

    test('a monthly rule on the 31st clamps to a shorter month', () {
      // 31 January -> 28 February 2027 (not a leap year), never March.
      expect(RecurrenceService.nextDue(RecurrenceRule.monthly(31), '2027-01-31'),
          '2027-02-28');
      // And then back to the 31st, because March has one.
      expect(RecurrenceService.nextDue(RecurrenceRule.monthly(31), '2027-02-28'),
          '2027-03-31');
      // 30-day month.
      expect(RecurrenceService.nextDue(RecurrenceRule.monthly(31), '2027-04-30'),
          '2027-05-31');
    });

    test('29 February in a leap year and in a non-leap year', () {
      final rule = RecurrenceRule.monthly(29);
      // 2028 is a leap year: the 29th exists.
      expect(RecurrenceService.nextDue(rule, '2028-01-29'), '2028-02-29');
      // 2027 is not: the rule lands on the 28th instead of skipping February.
      expect(RecurrenceService.nextDue(rule, '2027-01-29'), '2027-02-28');
      expect(RecurrenceService.nextDue(rule, '2027-02-28'), '2027-03-29');
    });

    test('a span across the 2026 Africa/Cairo DST change stays a calendar day',
        () {
      // Egypt goes back to standard time on the last Thursday of October; the
      // point is that a daily rule walks calendar days, not 24-hour spans, so
      // the date after the 29th is the 30th whatever the clock did.
      expect(RecurrenceService.nextDue(RecurrenceRule.daily, '2026-10-29'),
          '2026-10-30');
      final weekly = RecurrenceRule.weekly([1]);
      expect(RecurrenceService.nextDue(weekly, '2026-10-25'), '2026-10-26');
    });

    test('a month interval steps whole months, not thirty days', () {
      final everyTwo = RecurrenceRule.everyNMonths(2);
      // 31 January + 2 months is 31 March: 59 days, not 60.
      expect(RecurrenceService.nextDue(everyTwo, '2027-01-31'), '2027-03-31');
      expect(RecurrenceService.nextDue(everyTwo, '2027-03-31'), '2027-05-31');
      // A plain 30-day step would have landed on 2 March.
      expect(RecurrenceService.nextDue(everyTwo, '2027-01-31'),
          isNot('2027-03-02'));
    });

    test('a month interval clamps a 31st into a 30-day month', () {
      // 31 March + 1 month: April has 30 days.
      expect(RecurrenceService.nextDue(RecurrenceRule.everyNMonths(1),
          '2027-03-31'), '2027-04-30');
      // 31 May + 1 month: June has 30 days.
      expect(RecurrenceService.nextDue(RecurrenceRule.everyNMonths(1),
          '2027-05-31'), '2027-06-30');
      // And the clamp is not a skip: the next step keeps going.
      expect(RecurrenceService.nextDue(RecurrenceRule.everyNMonths(1),
          '2027-04-30'), '2027-05-30');
    });

    test('a month interval clamps a 31st into a 29-day February', () {
      // 2028 is a leap year: February has 29 days.
      expect(RecurrenceService.nextDue(RecurrenceRule.everyNMonths(1),
          '2028-01-31'), '2028-02-29');
      // 2027 is not: 28 days.
      expect(RecurrenceService.nextDue(RecurrenceRule.everyNMonths(1),
          '2027-01-31'), '2027-02-28');
      // Two months out of a 31st in a leap year keeps the 31st.
      expect(RecurrenceService.nextDue(RecurrenceRule.everyNMonths(2),
          '2028-01-31'), '2028-03-31');
    });

    test('a month interval crosses the year boundary', () {
      expect(RecurrenceService.nextDue(RecurrenceRule.everyNMonths(3),
          '2026-11-15'), '2027-02-15');
      expect(RecurrenceService.nextDue(RecurrenceRule.everyNMonths(12),
          '2026-12-25'), '2027-12-25');
    });

    test('a rule that cannot produce a date answers null, never a default', () {
      // A weekly rule with no weekday left after filtering.
      final empty = RecurrenceRule.weekly([9, 0]);
      expect(empty.isValid, isFalse);
      expect(RecurrenceService.nextDue(empty, '2026-12-25'), isNull);
      // An unreadable date.
      expect(RecurrenceService.nextDue(RecurrenceRule.daily, 'nope'), isNull);
      expect(RecurrenceService.nextDue(RecurrenceRule.daily, '2026-02-31'),
          isNull);
    });
  });

  group('isDue', () {
    test('never completed is not due: it is already open', () {
      expect(
        RecurrenceService.isDue(RecurrenceRule.daily, null, '2026-12-25'),
        isFalse,
      );
    });

    test('completed today is not due again today', () {
      expect(
        RecurrenceService.isDue(RecurrenceRule.daily, '2026-12-25', '2026-12-25'),
        isFalse,
      );
    });

    test('a daily rule completed yesterday is due today', () {
      expect(
        RecurrenceService.isDue(RecurrenceRule.daily, '2026-12-24', '2026-12-25'),
        isTrue,
      );
    });

    test('a weekly rule on Wednesday completed last Thursday waits', () {
      // Completed Thursday 2026-12-24; the next Wednesday is 2026-12-30.
      final wednesday = RecurrenceRule.weekly([3]);
      expect(
        RecurrenceService.isDue(wednesday, '2026-12-24', '2026-12-25'),
        isFalse,
      );
      expect(
        RecurrenceService.isDue(wednesday, '2026-12-24', '2026-12-29'),
        isFalse,
      );
      expect(
        RecurrenceService.isDue(wednesday, '2026-12-24', '2026-12-30'),
        isTrue,
      );
    });

    test('a completion 40 days ago is due exactly once', () {
      final weekly = RecurrenceRule.weekly([5]);
      expect(
        RecurrenceService.isDue(weekly, '2026-11-15', '2026-12-25'),
        isTrue,
      );
      // The rule is not a counter: it answers from the completion date, so
      // however many periods were missed there is one answer, not five.
      expect(
        RecurrenceService.nextDue(weekly, '2026-11-15'),
        '2026-11-20',
      );
    });

    test('an empty completion date is not a completion', () {
      expect(
        RecurrenceService.isDue(RecurrenceRule.daily, '   ', '2026-12-25'),
        isFalse,
      );
    });
  });

  group('labels', () {
    test('say the rule in Arabic', () {
      expect(RecurrenceService.label(RecurrenceRule.daily), 'كل يوم');
      expect(RecurrenceService.label(RecurrenceRule.weekly([1])), 'كل الاثنين');
      expect(
        RecurrenceService.label(RecurrenceRule.weekly([1, 4])),
        'كل الاثنين والخميس',
      );
      expect(RecurrenceService.label(RecurrenceRule.everyNDays(2)), 'كل يومين');
      expect(RecurrenceService.label(RecurrenceRule.everyNDays(5)), 'كل 5 أيام');
      expect(RecurrenceService.label(RecurrenceRule.monthly(1)), 'كل شهر يوم 1');
    });

    test('say a month interval the way it is typed', () {
      expect(RecurrenceService.label(RecurrenceRule.everyNMonths(2)),
          'كل شهرين');
      expect(RecurrenceService.label(RecurrenceRule.everyNMonths(3)),
          'كل 3 شهور');
      expect(RecurrenceService.shortLabel(RecurrenceRule.everyNMonths(2)),
          'كل شهرين');
      expect(RecurrenceService.shortLabel(RecurrenceRule.everyNMonths(6)),
          'كل 6 شهور');
    });

    test('have a short form for a dense row', () {
      expect(RecurrenceService.shortLabel(RecurrenceRule.daily), 'يومي');
      expect(RecurrenceService.shortLabel(RecurrenceRule.weekly([1])),
          'كل الاثنين');
      expect(RecurrenceService.shortLabel(RecurrenceRule.weekly([1, 4])),
          'أسبوعي');
      expect(RecurrenceService.shortLabel(RecurrenceRule.monthly(15)), 'شهري 15');
    });
  });

  group('the rule as stored', () {
    test('round trips through the one TEXT column', () {
      for (final rule in [
        RecurrenceRule.daily,
        RecurrenceRule.weekly([1, 4]),
        RecurrenceRule.everyNDays(3),
        RecurrenceRule.monthly(31),
        RecurrenceRule.everyNMonths(2),
        RecurrenceRule.everyNMonths(9),
      ]) {
        final back = RecurrenceRule.tryParse(rule.encode());
        expect(back, rule);
        expect(back!.encode(), rule.encode());
      }
    });

    test('an absent or unreadable rule is no rule, never daily', () {
      expect(RecurrenceRule.tryParse(null), isNull);
      expect(RecurrenceRule.tryParse(''), isNull);
      expect(RecurrenceRule.tryParse('not json'), isNull);
      expect(RecurrenceRule.tryParse('{"kind":"yearly"}'), isNull);
      expect(RecurrenceRule.tryParse('{"kind":"weekly","weekdays":[]}'), isNull);
      expect(
        RecurrenceRule.tryParse('{"kind":"everyNMonths","months":2}'),
        RecurrenceRule.everyNMonths(2),
      );
      expect(RecurrenceRule.tryParse('{"kind":"monthly"}'), isNull);
      expect(RecurrenceRule.tryParse('{"kind":"everyNMonths"}'), isNull);
      expect(RecurrenceRule.tryParse('{"kind":"everyNMonths","months":0}'),
          isNull);
    });
  });
}
