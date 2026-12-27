import 'dart:math';

enum PomodoroPhase { focus, shortBreak, longBreak }

/// Pure Pomodoro cycle logic: configurable [roundsPerCycle] focus sessions
/// separated by `(roundsPerCycle - 1)` short breaks (e.g., 4 focus rounds with
/// 3 breaks between them). After the final focus round completes, the cycle
/// finishes cleanly (`cycleCompleted: true`) and resets to Round 1.
class PomodoroService {
  static const int defaultRoundsPerCycle = 4;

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
  ///
  /// Zero is a floor, not a verdict: this is the countdown's number only. A
  /// session that runs past its end is measured by [computeOvertimeSeconds].
  static int computeRemainingSeconds({
    required int endTimeEpochMs,
    required int nowEpochMs,
  }) {
    final diffMs = endTimeEpochMs - nowEpochMs;
    if (diffMs <= 0) return 0;
    return (diffMs / 1000).ceil();
  }

  /// Computes how many whole seconds have run *past* [endTimeEpochMs], counted
  /// up from the wall clock.
  ///
  /// Zero before the end, so it is the mirror of [computeRemainingSeconds] on
  /// the other side of zero: at any instant exactly one of the two is non-zero
  /// (both are zero on the boundary itself). Rounded the same way, upwards, so
  /// the count-up does not sit a second behind the countdown it replaces.
  static int computeOvertimeSeconds({
    required int endTimeEpochMs,
    required int nowEpochMs,
  }) {
    final diffMs = nowEpochMs - endTimeEpochMs;
    if (diffMs <= 0) return 0;
    return (diffMs / 1000).ceil();
  }

  /// The one number every timer surface draws: seconds left while there are
  /// any, then the seconds past the end as a negative once [overtime] lets the
  /// session run on.
  ///
  /// A signed value rather than a second field is what keeps the tray, the
  /// floating pill and the restart snapshot agreeing: they all already carry
  /// one integer, and a session in overtime is still the same session.
  static int computeLiveSeconds({
    required int endTimeEpochMs,
    required int nowEpochMs,
    required bool overtime,
  }) {
    final left = computeRemainingSeconds(
      endTimeEpochMs: endTimeEpochMs,
      nowEpochMs: nowEpochMs,
    );
    if (left > 0 || !overtime) return left;
    return -computeOvertimeSeconds(
      endTimeEpochMs: endTimeEpochMs,
      nowEpochMs: nowEpochMs,
    );
  }

  /// The whole minutes a phase has actually run, from its planned
  /// [sessionTotalSec] and the [remainingSec] the wall clock last produced.
  ///
  /// Rounded up, so a session that ran 50:01 records 51 minutes: reporting it
  /// as 50 reads as a lie in the other direction. A negative [remainingSec] is
  /// overtime, and its minutes are included because they were really spent.
  static int elapsedMinutes({
    required int sessionTotalSec,
    required int remainingSec,
  }) {
    final elapsedSec = sessionTotalSec - remainingSec;
    if (elapsedSec <= 0) return 0;
    return (elapsedSec / 60).ceil();
  }

  /// Computes how many whole focus minutes should be newly credited given
  /// [totalSec], current [remainingSec], and [alreadyLoggedMinutes].
  ///
  /// With [allowOvertime] the minutes past the planned end are credited too: a
  /// session that runs on is still focusing, and the row it ends with has to
  /// agree with the minutes its ticks already put on today's counters.
  static int computeNewlyElapsedMinutes({
    required int totalSec,
    required int remainingSec,
    required int alreadyLoggedMinutes,
    bool allowOvertime = false,
  }) {
    if (totalSec <= 0) return 0;
    final rawElapsedSec = totalSec - remainingSec;
    final elapsedSec = allowOvertime
        ? (rawElapsedSec < 0 ? 0 : rawElapsedSec)
        : rawElapsedSec.clamp(0, totalSec);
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
          // The last round of a set is followed by the long break (#166). The
          // counter resets when that break ends, not here, so the round that
          // just finished still reads as the last one while the break runs.
          return (
            phase: PomodoroPhase.longBreak,
            focusDoneInCycle: focusDoneInCycle,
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
        // The set is over: the focus round after the long break is round 1.
        return (
          phase: PomodoroPhase.focus,
          focusDoneInCycle: 0,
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

  /// The one formatter every surface draws the timer with.
  ///
  /// A negative count is the session running past its end, and it is shown as
  /// `+MM:SS` so it can never be mistaken for time still left. Minutes are not
  /// capped at 59: an overtime session that crosses an hour reads `+61:00`,
  /// which is the number the user cares about, not a second field to read.
  static String formatClock(int totalSeconds) {
    final overtime = totalSeconds < 0;
    final safe = overtime ? -totalSeconds : totalSeconds;
    final mins = (safe ~/ 60).toString().padLeft(2, '0');
    final secs = (safe % 60).toString().padLeft(2, '0');
    return overtime ? '+$mins:$secs' : '$mins:$secs';
  }
}
