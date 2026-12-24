import 'dart:async';

import '../services/pomodoro_service.dart';

/// The live Pomodoro countdown: phase, remaining time, wall-clock end and the
/// tick loop. Owned by [TimerSessionController] so Full Mode, Mini Mode and the
/// tray read one set of numbers; the UI keeps the sounds, notifications and
/// dialogs around it.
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

  Timer? _ticker;

  bool get isPausedMidSession =>
      !running &&
      endTimeEpochMs == null &&
      remainingSec > 0 &&
      remainingSec < sessionTotalSec;

  /// Runs [onTick] once a second until [stopTicker].
  void startTicker(void Function() onTick) {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => onTick());
  }

  void stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Starts (or resumes) the countdown from the current [remainingSec].
  void startAt(int nowMs) {
    running = true;
    endTimeEpochMs = nowMs + remainingSec * 1000;
  }

  /// Freezes the countdown at the time the wall clock says is left.
  void pauseAt(int nowMs) {
    final end = endTimeEpochMs;
    if (end != null) {
      remainingSec = PomodoroService.computeRemainingSeconds(
        endTimeEpochMs: end,
        nowEpochMs: nowMs,
      );
    }
    running = false;
    endTimeEpochMs = null;
    stopTicker();
  }

  /// Stops without touching the remaining time.
  void stopAt() {
    running = false;
    endTimeEpochMs = null;
    stopTicker();
  }

  /// Recomputes [remainingSec] from the wall clock and returns it.
  int syncRemaining(int nowMs) {
    final end = endTimeEpochMs;
    if (end == null) return remainingSec;
    remainingSec = PomodoroService.computeRemainingSeconds(
      endTimeEpochMs: end,
      nowEpochMs: nowMs,
    );
    return remainingSec;
  }

  /// Credits whole focus minutes that have elapsed since the last credit and
  /// returns how many were newly credited.
  int creditFocusMinutes(int newRemainingSec) {
    final delta = PomodoroService.computeNewlyElapsedMinutes(
      totalSec: sessionTotalSec,
      remainingSec: newRemainingSec,
      alreadyLoggedMinutes: loggedFocusMinutes,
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
