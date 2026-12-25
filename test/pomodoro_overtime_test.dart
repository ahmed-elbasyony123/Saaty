import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';

/// The pure arithmetic of overtime (#98): the seconds past a phase's end, the
/// one number every surface draws, and the minutes a session of that length
/// actually spent.
void main() {
  const end = 1000000; // an arbitrary wall-clock instant

  group('computeOvertimeSeconds', () {
    test('is zero before the end and on the boundary itself', () {
      expect(
        PomodoroService.computeOvertimeSeconds(
          endTimeEpochMs: end,
          nowEpochMs: end - 60000,
        ),
        0,
      );
      expect(
        PomodoroService.computeOvertimeSeconds(
          endTimeEpochMs: end,
          nowEpochMs: end,
        ),
        0,
      );
    });

    test('counts up once the clock is past the end', () {
      expect(
        PomodoroService.computeOvertimeSeconds(
          endTimeEpochMs: end,
          nowEpochMs: end + 1000,
        ),
        1,
      );
      expect(
        PomodoroService.computeOvertimeSeconds(
          endTimeEpochMs: end,
          nowEpochMs: end + 90 * 1000,
        ),
        90,
      );
    });

    test('rounds up, like the countdown it takes over from', () {
      // 999 ms past the end is already the first overtime second, exactly as
      // 999 ms of countdown left is already the last one.
      expect(
        PomodoroService.computeOvertimeSeconds(
          endTimeEpochMs: end,
          nowEpochMs: end + 999,
        ),
        1,
      );
      expect(
        PomodoroService.computeRemainingSeconds(
          endTimeEpochMs: end,
          nowEpochMs: end - 999,
        ),
        1,
      );
    });
  });

  group('computeLiveSeconds', () {
    test('stops at zero without overtime', () {
      expect(
        PomodoroService.computeLiveSeconds(
          endTimeEpochMs: end,
          nowEpochMs: end + 90 * 1000,
          overtime: false,
        ),
        0,
      );
    });

    test('goes negative past the end with overtime', () {
      expect(
        PomodoroService.computeLiveSeconds(
          endTimeEpochMs: end,
          nowEpochMs: end + 90 * 1000,
          overtime: true,
        ),
        -90,
      );
    });

    test('is the plain countdown while there is time left', () {
      expect(
        PomodoroService.computeLiveSeconds(
          endTimeEpochMs: end,
          nowEpochMs: end - 61 * 1000,
          overtime: true,
        ),
        61,
      );
    });
  });

  group('formatClock', () {
    test('renders a countdown unchanged', () {
      expect(PomodoroService.formatClock(0), '00:00');
      expect(PomodoroService.formatClock(59), '00:59');
      expect(PomodoroService.formatClock(61 * 60), '61:00');
    });

    test('renders overtime as +MM:SS, never as time left', () {
      expect(PomodoroService.formatClock(-1), '+00:01');
      expect(PomodoroService.formatClock(-59), '+00:59');
      expect(PomodoroService.formatClock(-90), '+01:30');
      expect(PomodoroService.formatClock(-61 * 60), '+61:00');
    });

    test('a session that crosses an hour keeps counting in minutes', () {
      // 61 minutes of overtime is +61:00, not +01:01:00: the minute count is
      // the number the user cares about and it never wraps.
      expect(PomodoroService.formatClock(-(61 * 60 + 1)), '+61:01');
    });
  });

  group('elapsedMinutes', () {
    test('is the planned length while the countdown is running', () {
      expect(
        PomodoroService.elapsedMinutes(sessionTotalSec: 3000, remainingSec: 0),
        50,
      );
      expect(
        PomodoroService.elapsedMinutes(sessionTotalSec: 3000, remainingSec: 900),
        35,
      );
    });

    test('rounds up from elapsed seconds, so 50:01 records 51', () {
      expect(
        PomodoroService.elapsedMinutes(sessionTotalSec: 3000, remainingSec: -1),
        51,
      );
    });

    test('counts the overtime a session actually ran', () {
      expect(
        PomodoroService.elapsedMinutes(
          sessionTotalSec: 3000,
          remainingSec: -90,
        ),
        52,
        reason:
            '50:00 plus 1:30 is 51:30 elapsed, and the rule rounds up. The '
            'issue prose expects 51 for this case, which only flooring could '
            'produce, and flooring contradicts its own 50:01 -> 51 example.',
      );
    });

    test('is zero for a phase that has not run yet', () {
      expect(
        PomodoroService.elapsedMinutes(
          sessionTotalSec: 3000,
          remainingSec: 3000,
        ),
        0,
      );
    });
  });

  group('computeNewlyElapsedMinutes', () {
    test('stops crediting at the planned length without overtime', () {
      expect(
        PomodoroService.computeNewlyElapsedMinutes(
          totalSec: 3000,
          remainingSec: -120,
          alreadyLoggedMinutes: 50,
        ),
        0,
      );
    });

    test('keeps crediting past the planned length with overtime', () {
      expect(
        PomodoroService.computeNewlyElapsedMinutes(
          totalSec: 3000,
          remainingSec: -120,
          alreadyLoggedMinutes: 50,
          allowOvertime: true,
        ),
        2,
      );
    });
  });
}
