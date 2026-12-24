import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/state/pomodoro_timer.dart';

/// Seam: the live timer state machine, driven by an explicit clock.
void main() {
  group('PomodoroTimer', () {
    test('starts counting down from the phase total', () {
      final timer = PomodoroTimer(remainingSec: 25 * 60);

      timer.startAt(1000);

      expect(timer.running, isTrue);
      expect(timer.endTimeEpochMs, 1000 + 25 * 60 * 1000);
    });

    test('reports the remaining time from the wall clock', () {
      final timer = PomodoroTimer(remainingSec: 25 * 60);
      timer.startAt(0);

      final remaining = timer.syncRemaining(10 * 1000);

      expect(remaining, 25 * 60 - 10);
      expect(timer.remainingSec, 25 * 60 - 10);
    });

    test('pausing freezes the remaining time', () {
      final timer = PomodoroTimer(remainingSec: 25 * 60);
      timer.startAt(0);
      timer.syncRemaining(60 * 1000);

      timer.pauseAt(90 * 1000);

      expect(timer.running, isFalse);
      expect(timer.endTimeEpochMs, isNull);
      expect(timer.remainingSec, 25 * 60 - 90);
    });

    test('resuming keeps the frozen time', () {
      final timer = PomodoroTimer(remainingSec: 25 * 60);
      timer.startAt(0);
      timer.pauseAt(60 * 1000);
      final frozen = timer.remainingSec;

      timer.startAt(120 * 1000);

      expect(timer.running, isTrue);
      expect(timer.endTimeEpochMs, 120 * 1000 + frozen * 1000);
      expect(timer.remainingSec, frozen);
    });

    test('a finished countdown reports zero and stops running', () {
      final timer = PomodoroTimer(remainingSec: 60);
      timer.startAt(0);

      final remaining = timer.syncRemaining(61 * 1000);

      expect(remaining, 0);
      expect(timer.remainingSec, 0);
    });

    test('reset restores a phase total and clears the countdown', () {
      final timer = PomodoroTimer(remainingSec: 60);
      timer.startAt(0);

      timer.resetTo(5 * 60);

      expect(timer.running, isFalse);
      expect(timer.endTimeEpochMs, isNull);
      expect(timer.remainingSec, 5 * 60);
      expect(timer.sessionTotalSec, 5 * 60);
    });

    test('credits elapsed focus minutes once', () {
      final timer = PomodoroTimer(remainingSec: 25 * 60);
      timer.startAt(0);

      final first = timer.creditFocusMinutes(24 * 60);
      final second = timer.creditFocusMinutes(24 * 60);

      expect(first, 1);
      expect(second, 0);
      expect(timer.loggedFocusMinutes, 1);
    });
  });
}
