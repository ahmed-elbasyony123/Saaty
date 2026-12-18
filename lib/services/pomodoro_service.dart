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
