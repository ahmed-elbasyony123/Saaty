import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';

void main() {
  group('PomodoroService cycle', () {
    test('focus goes to short break and counts one session', () {
      final next = PomodoroService.advance(
        finished: PomodoroPhase.focus,
        focusDoneInCycle: 0,
      );
      expect(next.phase, PomodoroPhase.shortBreak);
      expect(next.focusDoneInCycle, 1);
    });

    test('short break goes back to focus and keeps the count', () {
      final next = PomodoroService.advance(
        finished: PomodoroPhase.shortBreak,
        focusDoneInCycle: 2,
      );
      expect(next.phase, PomodoroPhase.focus);
      expect(next.focusDoneInCycle, 2);
    });

    test('fourth focus goes to long break and resets the count', () {
      final next = PomodoroService.advance(
        finished: PomodoroPhase.focus,
        focusDoneInCycle: 3,
      );
      expect(next.phase, PomodoroPhase.longBreak);
      expect(next.focusDoneInCycle, 0);
    });

    test('long break goes back to focus', () {
      final next = PomodoroService.advance(
        finished: PomodoroPhase.longBreak,
        focusDoneInCycle: 0,
      );
      expect(next.phase, PomodoroPhase.focus);
      expect(next.focusDoneInCycle, 0);
    });

    test('full cycle: 4 focus sessions give short, short, short, long', () {
      var phase = PomodoroPhase.focus;
      var done = 0;
      final breaks = <PomodoroPhase>[];
      for (var i = 0; i < 4; i++) {
        final afterFocus =
            PomodoroService.advance(finished: phase, focusDoneInCycle: done);
        breaks.add(afterFocus.phase);
        done = afterFocus.focusDoneInCycle;
        final afterBreak = PomodoroService.advance(
          finished: afterFocus.phase,
          focusDoneInCycle: done,
        );
        phase = afterBreak.phase;
        done = afterBreak.focusDoneInCycle;
      }
      expect(breaks, [
        PomodoroPhase.shortBreak,
        PomodoroPhase.shortBreak,
        PomodoroPhase.shortBreak,
        PomodoroPhase.longBreak,
      ]);
      expect(phase, PomodoroPhase.focus);
    });

    test('durations come from settings minutes', () {
      expect(
        PomodoroService.durationSeconds(
          PomodoroPhase.focus,
          focusMinutes: 25,
          shortBreakMinutes: 5,
          longBreakMinutes: 15,
        ),
        25 * 60,
      );
      expect(
        PomodoroService.durationSeconds(
          PomodoroPhase.longBreak,
          focusMinutes: 25,
          shortBreakMinutes: 5,
          longBreakMinutes: 15,
        ),
        15 * 60,
      );
    });

    test('computeRemainingSeconds stays accurate after screen-off jump', () {
      const endMs = 1000000 + 25 * 60 * 1000;
      expect(
        PomodoroService.computeRemainingSeconds(
          endTimeEpochMs: endMs,
          nowEpochMs: 1000000 + 10 * 60 * 1000,
        ),
        15 * 60,
      );
      expect(
        PomodoroService.computeRemainingSeconds(
          endTimeEpochMs: endMs,
          nowEpochMs: endMs + 5000,
        ),
        0,
      );
    });

    test('computeNewlyElapsedMinutes catches up multiple minutes at once', () {
      expect(
        PomodoroService.computeNewlyElapsedMinutes(
          totalSec: 25 * 60,
          remainingSec: 15 * 60,
          alreadyLoggedMinutes: 2,
        ),
        8,
      );
      expect(
        PomodoroService.computeNewlyElapsedMinutes(
          totalSec: 25 * 60,
          remainingSec: 0,
          alreadyLoggedMinutes: 25,
        ),
        0,
      );
    });
  });
}
