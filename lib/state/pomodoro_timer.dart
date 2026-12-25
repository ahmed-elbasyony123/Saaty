import '../services/pomodoro_service.dart';

/// A start/pause request that came from outside the home screen.
enum PomodoroControlCommand { none, toggleStartPause }

/// The live Pomodoro countdown: phase, remaining time, wall-clock end and the
/// focus minutes credited so far.
///
/// It holds no clock of its own. [TimerSessionController] owns the one ticker
/// that drives it, so Full Mode, Mini Mode and the tray read one set of
/// numbers and no surface can start a second loop.
class PomodoroTimer {
  PomodoroTimer({int? remainingSec, this.phase = PomodoroPhase.focus})
    : remainingSec = remainingSec ?? 25 * 60,
      sessionTotalSec = remainingSec ?? 25 * 60;

  PomodoroPhase phase;
  int remainingSec;
  int sessionTotalSec;
  int loggedFocusMinutes = 0;
  int? endTimeEpochMs;
  bool running = false;

  bool get isPausedMidSession =>
      !running &&
      endTimeEpochMs == null &&
      remainingSec != 0 &&
      remainingSec < sessionTotalSec;

  /// True once the session has run past its planned end. The countdown's
  /// number is negative there, which is the only place a negative is possible.
  bool get isOvertime => remainingSec < 0;

  /// Starts (or resumes) the countdown from the current [remainingSec].
  void startAt(int nowMs) {
    running = true;
    endTimeEpochMs = nowMs + remainingSec * 1000;
  }

  /// Freezes the countdown at the time the wall clock says is left.
  ///
  /// With [overtime] a session paused past its end keeps its count-up frozen
  /// too: resuming it later must not quietly reset the overtime to zero.
  void pauseAt(int nowMs, {bool overtime = false}) {
    final end = endTimeEpochMs;
    if (end != null) {
      remainingSec = PomodoroService.computeLiveSeconds(
        endTimeEpochMs: end,
        nowEpochMs: nowMs,
        overtime: overtime,
      );
    }
    running = false;
    endTimeEpochMs = null;
  }

  /// Stops without touching the remaining time.
  void stopAt() {
    running = false;
    endTimeEpochMs = null;
  }

  /// Recomputes [remainingSec] from the wall clock and returns it.
  ///
  /// With [overtime] the number keeps going past zero as a negative instead of
  /// stopping at 0, so the session that ran on stays one session and its
  /// overtime is measured from the same end time rather than counted by hand.
  int syncRemaining(int nowMs, {bool overtime = false}) {
    final end = endTimeEpochMs;
    if (end == null) return remainingSec;
    remainingSec = PomodoroService.computeLiveSeconds(
      endTimeEpochMs: end,
      nowEpochMs: nowMs,
      overtime: overtime,
    );
    return remainingSec;
  }

  /// Credits whole focus minutes that have elapsed since the last credit and
  /// returns how many were newly credited.
  int creditFocusMinutes(int newRemainingSec, {bool allowOvertime = false}) {
    final delta = PomodoroService.computeNewlyElapsedMinutes(
      totalSec: sessionTotalSec,
      remainingSec: newRemainingSec,
      alreadyLoggedMinutes: loggedFocusMinutes,
      allowOvertime: allowOvertime,
    );
    if (delta > 0) loggedFocusMinutes += delta;
    return delta;
  }

  /// Restores a session that was persisted before the app was closed.
  void restore({
    required PomodoroPhase phase,
    required int sessionTotalSec,
    required int remainingSec,
    required int loggedFocusMinutes,
    int? endTimeEpochMs,
  }) {
    this.phase = phase;
    this.sessionTotalSec = sessionTotalSec;
    this.remainingSec = remainingSec;
    this.loggedFocusMinutes = loggedFocusMinutes;
    this.endTimeEpochMs = endTimeEpochMs;
    running = endTimeEpochMs != null;
  }

  /// Moves to [phase] with a fresh [totalSec] and stops the countdown.
  void advanceTo(PomodoroPhase phase, int totalSec) {
    stopAt();
    this.phase = phase;
    sessionTotalSec = totalSec;
    remainingSec = totalSec;
    loggedFocusMinutes = 0;
  }

  /// Sets the remaining time of a paused session.
  void setRemaining(int sec) {
    remainingSec = sec;
  }

  /// Keeps the session total honest when a phase outgrew it (init/reset).
  void prepare(int totalSec) {
    if (sessionTotalSec < remainingSec) sessionTotalSec = totalSec;
  }

  /// Puts the timer back to [totalSec] for the current phase.
  void resetTo(int totalSec) {
    stopAt();
    sessionTotalSec = totalSec;
    remainingSec = totalSec;
    loggedFocusMinutes = 0;
  }
}
