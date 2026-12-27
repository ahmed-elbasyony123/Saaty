import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';

void main() {
  group('PomodoroService cycle', () {
    test('focus goes to short break and counts one session', () {
      final next = PomodoroService.advance(
        finished: PomodoroPhase.focus,
        focusDoneInCycle: 0,
        roundsPerCycle: 4,
      );
      expect(next.phase, PomodoroPhase.shortBreak);
      expect(next.focusDoneInCycle, 1);
      expect(next.cycleCompleted, isFalse);
    });

    test('short break goes back to focus and keeps the count', () {
      final next = PomodoroService.advance(
        finished: PomodoroPhase.shortBreak,
        focusDoneInCycle: 2,
        roundsPerCycle: 4,
      );
      expect(next.phase, PomodoroPhase.focus);
      expect(next.focusDoneInCycle, 2);
      expect(next.cycleCompleted, isFalse);
    });

    test('final focus round completes cycle cleanly and resets count', () {
      final next = PomodoroService.advance(
        finished: PomodoroPhase.focus,
        focusDoneInCycle: 3,
        roundsPerCycle: 4,
      );
      // The last round is followed by the long break, and the counter resets
      // when that break ends (#166).
      expect(next.phase, PomodoroPhase.longBreak);
      expect(next.focusDoneInCycle, 3);
      expect(next.cycleCompleted, isTrue);
    });

    test('full cycle of 4 focus sessions has 3 short breaks and a long one',
        () {
      var phase = PomodoroPhase.focus;
      var done = 0;
      var breakCount = 0;
      var completed = false;
      for (var i = 0; i < 4; i++) {
        final afterFocus = PomodoroService.advance(
          finished: phase,
          focusDoneInCycle: done,
          roundsPerCycle: 4,
        );
        done = afterFocus.focusDoneInCycle;
        if (afterFocus.cycleCompleted) {
          completed = true;
          phase = afterFocus.phase;
          break;
        }
        expect(afterFocus.phase, PomodoroPhase.shortBreak);
        breakCount++;
        final afterBreak = PomodoroService.advance(
          finished: afterFocus.phase,
          focusDoneInCycle: done,
          roundsPerCycle: 4,
        );
        phase = afterBreak.phase;
        done = afterBreak.focusDoneInCycle;
      }
      expect(breakCount, 3);
      expect(completed, isTrue);
      // The 4th round ends the set on the long break (#166).
      expect(phase, PomodoroPhase.longBreak);
      expect(done, 3, reason: 'the counter resets when the long break ends');
    });

    test('single-round cycle goes straight to the long break', () {
      final next = PomodoroService.advance(
        finished: PomodoroPhase.focus,
        focusDoneInCycle: 0,
        roundsPerCycle: 1,
      );
      expect(next.cycleCompleted, isTrue);
      expect(next.phase, PomodoroPhase.longBreak);
      // The counter resets when the long break ends, not before.
      expect(next.focusDoneInCycle, 0);
    });

    test('the long break ends the set at round 1', () {
      final next = PomodoroService.advance(
        finished: PomodoroPhase.longBreak,
        focusDoneInCycle: 3,
        roundsPerCycle: 4,
      );
      expect(next.phase, PomodoroPhase.focus);
      expect(next.focusDoneInCycle, 0);
      expect(next.cycleCompleted, isFalse);
    });

    test('durations come from settings minutes', () {
      expect(
        PomodoroService.durationSeconds(
          PomodoroPhase.focus,
          focusMinutes: 50,
          shortBreakMinutes: 5,
          longBreakMinutes: 15,
        ),
        50 * 60,
      );
      expect(
        PomodoroService.durationSeconds(
          PomodoroPhase.shortBreak,
          focusMinutes: 50,
          shortBreakMinutes: 5,
          longBreakMinutes: 15,
        ),
        5 * 60,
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
