import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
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

    test('restoring a running session keeps it counting', () {
      final timer = PomodoroTimer();

      timer.restore(
        phase: PomodoroPhase.shortBreak,
        sessionTotalSec: 300,
        remainingSec: 120,
        loggedFocusMinutes: 3,
        endTimeEpochMs: 900000,
      );

      expect(timer.phase, PomodoroPhase.shortBreak);
      expect(timer.sessionTotalSec, 300);
      expect(timer.remainingSec, 120);
      expect(timer.loggedFocusMinutes, 3);
      expect(timer.running, isTrue);
    });

    test('restoring a paused session leaves it stopped', () {
      final timer = PomodoroTimer();

      timer.restore(
        phase: PomodoroPhase.focus,
        sessionTotalSec: 1500,
        remainingSec: 600,
        loggedFocusMinutes: 15,
      );

      expect(timer.running, isFalse);
      expect(timer.endTimeEpochMs, isNull);
      expect(timer.isPausedMidSession, isTrue);
    });

    test('advancing to the next phase starts it fresh', () {
      final timer = PomodoroTimer(remainingSec: 60);
      timer.startAt(0);

      timer.advanceTo(PomodoroPhase.shortBreak, 5 * 60);

      expect(timer.phase, PomodoroPhase.shortBreak);
      expect(timer.remainingSec, 5 * 60);
      expect(timer.sessionTotalSec, 5 * 60);
      expect(timer.loggedFocusMinutes, 0);
      expect(timer.running, isFalse);
    });

    test('setting the remaining time keeps the session total', () {
      final timer = PomodoroTimer(remainingSec: 1500);

      timer.setRemaining(600);

      expect(timer.remainingSec, 600);
      expect(timer.sessionTotalSec, 1500);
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

  test('PomodoroTimer prepare raises the session total when the phase outgrew it', () {
    final timer = PomodoroTimer(remainingSec: 900)..sessionTotalSec = 600;
    timer.prepare(1500);
    expect(timer.sessionTotalSec, 1500);
    expect(timer.remainingSec, 900);
    expect(timer.running, isFalse);
  });

  test('PomodoroTimer prepare leaves a total that already fits', () {
    final timer = PomodoroTimer(remainingSec: 900)..sessionTotalSec = 1500;
    timer.prepare(1500);
    expect(timer.sessionTotalSec, 1500);
    expect(timer.remainingSec, 900);
  });
}
