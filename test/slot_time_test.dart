import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';

void main() {
  group('minutesLeftInSlot', () {
    test('counts the real minutes left at 11:36 PM', () {
      expect(minutesLeftInSlot(23, 1, 23 * 60 + 36), 24);
    });

    test('never reports less than a minute', () {
      expect(minutesLeftInSlot(23, 1, 23 * 60 + 59), 1);
      expect(minutesLeftInSlot(23, 1, 23 * 60 + 59 + 30), 1);
    });

    test('uses the whole span of a multi-hour slot', () {
      expect(minutesLeftInSlot(20, 2, 20 * 60 + 15), 105);
    });
  });

  group('slotStartForHourOfTimestamp', () {
    test('keeps an hour after midnight instead of folding it to 8 AM', () {
      expect(slotStartForHourOfTimestamp(0, 8, 1), 0);
      expect(slotStartForHourOfTimestamp(6, 8, 1), 6);
    });

    test('matches the day-grid slot inside the configured window', () {
      expect(slotStartForHourOfTimestamp(23, 8, 1), 23);
      expect(slotStartForHourOfTimestamp(14, 8, 2), 14);
    });

    test('the old helper still clamps for day-grid callers', () {
      expect(slotStartForHour(0, 8, 1), 8);
    });
  });
}
