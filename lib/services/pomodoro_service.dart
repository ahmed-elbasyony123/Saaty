import 'dart:math';

enum PomodoroPhase { focus, shortBreak, longBreak }

/// Pure Pomodoro cycle logic: configurable [roundsPerCycle] focus sessions
/// separated by `(roundsPerCycle - 1)` short breaks (e.g., 4 focus rounds with
/// 3 breaks between them). After the final focus round completes, the cycle
/// finishes cleanly (`cycleCompleted: true`) and resets to Round 1.
class PomodoroService {
  static const int defaultRoundsPerCycle = 4;
  static const int longBreakEvery = 4;

  /// A session id that stays unique across devices.
  ///
  /// The millisecond alone is not enough: two devices that finish a session in
  /// the same millisecond would collide on the primary key, and the cloud row
  /// would silently swallow one of them. The random suffix keeps them apart.
  static String newSessionId({int? nowMs, Random? random}) {
    final ms = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final rnd = random ?? Random();
    final suffix = rnd.nextInt(1 << 20).toRadixString(16).padLeft(5, '0');
    return 'p_${ms}_$suffix';
  }

  static int durationSeconds(
    PomodoroPhase phase, {
    required int focusMinutes,
    required int shortBreakMinutes,
    required int longBreakMinutes,
  }) {
    switch (phase) {
      case PomodoroPhase.focus:
        return focusMinutes * 60;
      case PomodoroPhase.shortBreak:
        return shortBreakMinutes * 60;
      case PomodoroPhase.longBreak:
        return longBreakMinutes * 60;
    }
  }

  /// Computes remaining whole seconds from a wall-clock [endTimeEpochMs] so
  /// timers stay accurate even when the screen turns off or the app pauses.
  static int computeRemainingSeconds({
    required int endTimeEpochMs,
    required int nowEpochMs,
  }) {
    final diffMs = endTimeEpochMs - nowEpochMs;
    if (diffMs <= 0) return 0;
    return (diffMs / 1000).ceil();
  }

  /// Computes how many whole focus minutes should be newly credited given
  /// [totalSec], current [remainingSec], and [alreadyLoggedMinutes].
  static int computeNewlyElapsedMinutes({
    required int totalSec,
    required int remainingSec,
    required int alreadyLoggedMinutes,
  }) {
    if (totalSec <= 0) return 0;
    final elapsedSec = (totalSec - remainingSec).clamp(0, totalSec);
    final totalElapsedMin = elapsedSec ~/ 60;
    final delta = totalElapsedMin - alreadyLoggedMinutes;
    return delta > 0 ? delta : 0;
  }

  /// Returns the next phase, the updated count of focus sessions done in the
  /// current cycle, and whether the full cycle of [roundsPerCycle] focus
  /// sessions just finished.
  static ({PomodoroPhase phase, int focusDoneInCycle, bool cycleCompleted})
      advance({
    required PomodoroPhase finished,
    required int focusDoneInCycle,
    int roundsPerCycle = defaultRoundsPerCycle,
  }) {
    final safeRounds = roundsPerCycle.clamp(1, 12);
    switch (finished) {
      case PomodoroPhase.focus:
        final done = focusDoneInCycle + 1;
        if (done >= safeRounds) {
          return (
            phase: PomodoroPhase.focus,
            focusDoneInCycle: 0,
            cycleCompleted: true,
          );
        }
        return (
          phase: PomodoroPhase.shortBreak,
          focusDoneInCycle: done,
          cycleCompleted: false,
        );
      case PomodoroPhase.shortBreak:
        return (
          phase: PomodoroPhase.focus,
          focusDoneInCycle: focusDoneInCycle,
          cycleCompleted: false,
        );
      case PomodoroPhase.longBreak:
        return (
          phase: PomodoroPhase.focus,
          focusDoneInCycle: focusDoneInCycle,
          cycleCompleted: false,
        );
    }
  }

  static String phaseLabelArabic(PomodoroPhase phase) {
    switch (phase) {
      case PomodoroPhase.focus:
        return 'جلسة تركيز';
      case PomodoroPhase.shortBreak:
        return 'راحة قصيرة';
      case PomodoroPhase.longBreak:
        return 'راحة طويلة';
    }
  }

  static String formatClock(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final mins = (safe ~/ 60).toString().padLeft(2, '0');
    final secs = (safe % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }
}
