enum PomodoroPhase { focus, shortBreak, longBreak }

/// Pure Pomodoro cycle logic: focus -> short break, and a long break after
/// every [longBreakEvery] focus sessions.
class PomodoroService {
  static const int longBreakEvery = 4;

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

  /// Returns the next phase and the updated count of focus sessions done in
  /// the current cycle. The counter resets after a long break.
  static ({PomodoroPhase phase, int focusDoneInCycle}) advance({
    required PomodoroPhase finished,
    required int focusDoneInCycle,
  }) {
    switch (finished) {
      case PomodoroPhase.focus:
        final done = focusDoneInCycle + 1;
        if (done >= longBreakEvery) {
          return (phase: PomodoroPhase.longBreak, focusDoneInCycle: 0);
        }
        return (phase: PomodoroPhase.shortBreak, focusDoneInCycle: done);
      case PomodoroPhase.shortBreak:
        return (phase: PomodoroPhase.focus, focusDoneInCycle: focusDoneInCycle);
      case PomodoroPhase.longBreak:
        return (phase: PomodoroPhase.focus, focusDoneInCycle: focusDoneInCycle);
    }
  }

  /// Formats seconds as MM:SS (e.g. 1500 -> "25:00").
  static String formatClock(int totalSeconds) {
    final sec = totalSeconds < 0 ? 0 : totalSeconds;
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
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
}
