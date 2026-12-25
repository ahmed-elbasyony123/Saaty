import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../services/app_log.dart';
import '../../services/focus_telemetry.dart';
import '../../services/hard_mode_service.dart';
import '../../services/haptic_service.dart';
import '../../services/notification_service.dart';
import '../../services/pomodoro_service.dart';
import '../../services/sound_service.dart';
import '../../services/streak_service.dart';
import '../app_session_state.dart';
import '../pomodoro_timer.dart';
import '../session_hooks.dart';
import 'busy_hours.dart';

/// The window a finished Pomodoro covered, reconstructed from the instant it
/// ended and its length: it began [minutes] before [endedAt].
///
/// This is the fallback for a caller that has no captured start, which today is
/// only a manual log. A live session is stamped with the instant it really
/// began: a pause makes this subtraction late by the paused time. The date key
/// comes from the start, so a session that crosses midnight is recorded under
/// the day it began.
({DateTime startedAt, String dateKey}) pomodoroSessionWindow(
  DateTime endedAt,
  int minutes,
) {
  final startedAt = endedAt.subtract(Duration(minutes: minutes));
  return (startedAt: startedAt, dateKey: formatDateKey(startedAt));
}

/// Where a check-in opened for a finished session belongs: the slot the session
/// started in, on the day it started.
///
/// It takes the instant the session really began, not the instant it ended plus
/// a duration, so a session that was paused in the middle is filed under the
/// hour and day it actually started in. An hour on its own cannot say which day
/// it belongs to: a session that ran 23:40 to 00:05 still started at hour 23,
/// and the day that hour belongs to is the previous one.
({String dateKey, int hour}) sessionCheckinTarget({
  required DateTime startedAt,
  required int startHour,
  required int interval,
}) {
  return (
    dateKey: formatDateKey(startedAt),
    hour: slotStartForHourOfTimestamp(startedAt.hour, startHour, interval),
  );
}

/// The sound and haptic cues a session makes.
///
/// Behind a seam so the controller can run a whole session with no audio
/// backend (tests, and any surface that has no widget tree).
abstract class TimerFeedback {
  void tap();
  void focusStart();
  void breakStart();
  void pauseSound();
  void tick();
  void success();
  void breakEnd();
}

/// Production cues: the same sounds and haptics the screen used to make.
class SystemTimerFeedback implements TimerFeedback {
  const SystemTimerFeedback();

  @override
  void tap() => HapticService.medium();

  @override
  void focusStart() => SoundService.focusStart();

  @override
  void breakStart() => SoundService.breakStart();

  @override
  void pauseSound() => SoundService.focusPause();

  @override
  void tick() => SoundService.pomodoroTick();

  @override
  void success() => HapticService.success();

  @override
  void breakEnd() => SoundService.breakEnd();
}

/// Silent cues for tests and headless surfaces.
class NoopTimerFeedback implements TimerFeedback {
  int taps = 0;
  int starts = 0;
  int pauses = 0;
  int ticks = 0;
  int successes = 0;

  @override
  void tap() => taps++;

  @override
  void focusStart() => starts++;

  @override
  void breakStart() => starts++;

  @override
  void pauseSound() => pauses++;

  @override
  void tick() => ticks++;

  @override
  void success() => successes++;

  @override
  void breakEnd() {}
}

/// The end-of-phase alarm that outlives the app (Android's notification).
///
/// It fires at the phase's end either way: with overtime on that instant is
/// still the cue the user hears, it just no longer means the session ended.
/// [overtime] tells the alarm which copy to use and [plannedMinutes] is the
/// length it names.
abstract class PomodoroAlarm {
  Future<void> schedule({
    required DateTime endTime,
    required PomodoroPhase phase,
    required String taskTitle,
    required bool showOngoing,
    required String soundKey,
    int plannedMinutes = 0,
    bool overtime = false,
  });

  Future<void> cancel();
}

/// Production alarm: the Android local notification.
class SystemPomodoroAlarm implements PomodoroAlarm {
  const SystemPomodoroAlarm();

  @override
  Future<void> schedule({
    required DateTime endTime,
    required PomodoroPhase phase,
    required String taskTitle,
    required bool showOngoing,
    required String soundKey,
    int plannedMinutes = 0,
    bool overtime = false,
  }) =>
      NotificationService.instance.schedulePomodoroEnd(
        endTime: endTime,
        phase: phase,
        taskTitle: taskTitle,
        showOngoing: showOngoing,
        soundKey: soundKey,
        plannedMinutes: plannedMinutes,
        overtime: overtime,
      );

  @override
  Future<void> cancel() => NotificationService.instance.cancelPomodoroEnd();
}

/// No alarm: platforms without the notification plugin, and tests.
class NoopPomodoroAlarm implements PomodoroAlarm {
  int scheduled = 0;
  int cancelled = 0;

  /// The last copy the session asked the alarm for, so a test can read what
  /// the user would have been told at the zero instant.
  bool lastOvertime = false;
  int lastPlannedMinutes = 0;

  @override
  Future<void> schedule({
    required DateTime endTime,
    required PomodoroPhase phase,
    required String taskTitle,
    required bool showOngoing,
    required String soundKey,
    int plannedMinutes = 0,
    bool overtime = false,
  }) async {
    scheduled++;
    lastOvertime = overtime;
    lastPlannedMinutes = plannedMinutes;
  }

  @override
  Future<void> cancel() async {
    cancelled++;
  }
}

/// A phase that just finished, for whichever surface is drawing the session.
///
/// The session is already recorded when this is emitted: the event only says
/// what to show. A surface with no widget tree simply has no listener.
class PomodoroCompletion {
  const PomodoroCompletion({
    required this.finishedPhase,
    required this.nextPhase,
    required this.durationMinutes,
    required this.xpEarned,
    required this.cycleCompleted,
    required this.roundIndex,
    required this.nextRoundIndex,
    required this.totalRounds,
    required this.goalId,
    required this.milestoneId,
    required this.taskText,
    required this.hardMode,
    required this.startedAt,
  });

  final PomodoroPhase finishedPhase;
  final PomodoroPhase nextPhase;
  final int durationMinutes;
  final int xpEarned;
  final bool cycleCompleted;
  final int roundIndex;
  final int nextRoundIndex;
  final int totalRounds;
  final String? goalId;
  final String? milestoneId;
  final String taskText;
  final bool hardMode;

  /// The instant the session really began, captured when it was started.
  final DateTime startedAt;

  bool get finishedFocus => finishedPhase == PomodoroPhase.focus;
}

/// Owns the live focus session: the countdown and its tick, the phase
/// completion, the session recording, and the floating timer.
///
/// Nothing outside this class drives the clock. Full Mode, Mini Mode and the
/// tray call [start], [pause] and [resetCurrentPhase] and read the same
/// numbers; the widget tree only renders what this holds, so hiding the
/// window or dropping to the tray cannot stop the countdown.
class TimerSessionController extends ChangeNotifier {
  TimerSessionController({
    required this.dependencies,
    required this.state,
    required this.hooks,
    DateTime Function()? clock,
    this.tickInterval = const Duration(seconds: 1),
    TimerFeedback? feedback,
    PomodoroAlarm? alarm,
  }) : _clock = clock ?? DateTime.now,
       feedback = feedback ?? const SystemTimerFeedback(),
       alarm = alarm ?? const SystemPomodoroAlarm(),
       _keepAwake = KeepAwakeLease(dependencies.keepAwake);

  /// The live countdown shared by Full Mode, Mini Mode and the tray.
  final PomodoroTimer timer = PomodoroTimer();

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;

  /// The sound and haptic cues of a session.
  final TimerFeedback feedback;

  /// The alarm that fires when the phase ends while the app is in the tray.
  final PomodoroAlarm alarm;

  /// Reads the wall clock. Injectable so a test can move time forward instead
  /// of waiting a real Pomodoro out.
  final DateTime Function() _clock;

  /// How often the running session re-reads the wall clock.
  final Duration tickInterval;

  final KeepAwakeLease _keepAwake;
  final StreamController<PomodoroCompletion> _completions =
      StreamController<PomodoroCompletion>.broadcast();

  static const String _activePomoKey = 'saaty_active_pomo_v1';
  static const String _foregroundActionKey = 'saaty_fgs_timer_action';

  Timer? _ticker;
  bool _disposed = false;
  bool _completing = false;

  /// The user's hard-mode switch for this session, as the screen last set it.
  bool _hardMode = false;
  bool _hardModeBroken = false;
  int? _leftAppAtMs;

  /// The instant the focus phase on screen actually began, captured when the
  /// user started it and carried in the persisted snapshot.
  ///
  /// The session row is stamped with this, never with `endedAt - duration`: a
  /// pause shifts that subtraction by the paused time, which moves a session
  /// across an hour boundary and, near midnight, into the wrong day.
  int? _sessionStartedAtMs;

  /// Focus rounds finished in the current cycle.
  int _focusDoneInCycle = 0;

  /// The day the cycle counter belongs to; it resets when the day turns over.
  late String _cycleDateKey = formatDateKey(_clock());

  /// Whether the AMOLED always-on view is up. It holds the screen awake
  /// alongside a running session.
  bool _aodActive = false;

  /// The stretches of the running session already left behind, oldest first.
  /// The subtask on screen is not in here yet: its stretch is still running.
  final List<PomodoroSegment> _closedSegments = [];

  /// The timer's logged focus minutes when the subtask on screen took over.
  int _segmentStartLoggedMinutes = 0;

  // ---------- Passive focus telemetry (#92) ----------

  /// Counts what the running focus session does: pauses, away time on Android,
  /// unfocused time on desktop. Measurements, not reconstructions.
  late final FocusTelemetryRecorder _telemetry = FocusTelemetryRecorder(
    clock: _clock,
  );

  /// The day's counters as they stood when this session began, read before the
  /// session adds anything. Fatigue is cumulative, so a row that does not carry
  /// them makes every later session look like the first one of the day.
  int? _sessionsTodayBefore;
  int? _focusMinutesTodayBefore;

  /// The device's UTC offset when the session began, and the platform it ran
  /// on. Stored because neither can be recovered later.
  int? _utcOffsetMinAtStart;
  String? _platformAtStart;

  /// Whether the app is in the background right now. Guards the asynchronous
  /// away check in [handleAppPaused] against a resume that lands first.
  bool _appInBackground = false;

  // ---------- What every surface reads ----------

  PomodoroPhase get phase => timer.phase;
  int get remainingSec => timer.remainingSec;
  int get sessionTotalSec => timer.sessionTotalSec;
  int get loggedFocusMinutes => timer.loggedFocusMinutes;
  int? get endTimeEpochMs => timer.endTimeEpochMs;
  bool get running => timer.running;

  /// The instant the focus session on screen began, or null when none has
  /// started yet.
  DateTime? get sessionStartedAt {
    final ms = _sessionStartedAtMs;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  bool get hardMode => _hardMode;
  bool get hardModeBroken => _hardModeBroken;
  bool get effectiveHardMode => dependencies.capabilities.effectiveHardMode(
    _hardMode,
  );

  int get focusDoneInCycle => _focusDoneInCycle;

  /// True while the ticker is scheduled. Never more than one.
  bool get isTicking => _ticker != null;

  /// True from the first tick of a focus phase until it is finished or reset.
  bool get sessionInProgress =>
      timer.phase == PomodoroPhase.focus &&
      (timer.running || timer.remainingSec < timer.sessionTotalSec);

  /// Whether this phase runs past its end instead of stopping at zero.
  ///
  /// Overtime is the focus phase's behaviour only: a break that ran on would
  /// need a decision about whether it counts against the session, and nothing
  /// asks for one.
  bool get overtimeApplies =>
      state.settings.overtimeEnabled && timer.phase == PomodoroPhase.focus;

  /// The planned length of the phase on screen, in whole minutes.
  int get plannedMinutes => (timer.sessionTotalSec / 60).round().clamp(1, 360);

  /// Minutes this session has logged on the subtask that is on screen now.
  int get segmentMinutes {
    final spent = timer.loggedFocusMinutes - _segmentStartLoggedMinutes;
    return spent < 0 ? 0 : spent;
  }

  /// Completed phases, for whichever surface draws the result.
  Stream<PomodoroCompletion> get completions => _completions.stream;

  int phaseTotalSec() => PomodoroService.durationSeconds(
    timer.phase,
    focusMinutes: state.settings.focusMinutes,
    shortBreakMinutes: state.settings.shortBreakMinutes,
    longBreakMinutes: state.settings.longBreakMinutes,
  );

  void setHardMode(bool enabled) {
    if (_hardMode == enabled) return;
    _hardMode = enabled;
    _notify();
  }

  /// Called by the screen when the AMOLED view opens or closes, so the same
  /// keep-awake lease covers a running session and the always-on display.
  void setAodActive(bool active) {
    if (_aodActive == active) return;
    _aodActive = active;
    _syncKeepAwake();
  }

  // ---------- Starting, pausing, resetting ----------

  /// Starts (or resumes) the countdown. Starting an already running session is
  /// a no-op: one ticker, one end time.
  void start() {
    if (_disposed || timer.running) return;
    final nowMs = _clock().millisecondsSinceEpoch;
    feedback.tap();
    if (timer.phase == PomodoroPhase.focus) {
      feedback.focusStart();
    } else {
      feedback.breakStart();
    }
    // The instant this focus phase began. Resuming after a pause keeps the
    // start already recorded: the session began when the user first pressed
    // start, not when they came back to it.
    if (timer.phase == PomodoroPhase.focus && _sessionStartedAtMs == null) {
      _sessionStartedAtMs = nowMs;
      _beginTelemetry(nowMs);
    } else if (timer.phase == PomodoroPhase.focus) {
      // Coming back from a pause: the pause it just left is now measured.
      _telemetry.resume(atMs: nowMs);
    }
    _hardModeBroken = false;
    _leftAppAtMs = null;
    timer.prepare(phaseTotalSec());
    timer.startAt(nowMs);
    if (effectiveHardMode && timer.phase == PomodoroPhase.focus) {
      unawaited(HardModeService.startScreenPinning());
    }
    _syncKeepAwake();
    _notifyFloatingTimer();
    setCinemaMode(true);
    unawaited(_persist());
    _startForegroundTimer();
    _scheduleAlarm();
    _startTicker();
    _notify();
  }

  /// Pauses a running session where the wall clock says it is.
  void pause() {
    if (!timer.running) return;
    feedback.tap();
    feedback.pauseSound();
    final pausedAtMs = _clock().millisecondsSinceEpoch;
    _telemetry.pause(atMs: pausedAtMs);
    timer.pauseAt(pausedAtMs, overtime: overtimeApplies);
    _stopTicker();
    _leftAppAtMs = null;
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(alarm.cancel());
    _syncKeepAwake();
    unawaited(_persist());
    _notifyFloatingTimer();
    _notify();
  }

  void toggleStartPause() {
    if (timer.running) {
      pause();
    } else {
      start();
    }
  }

  /// Drops the current phase back to its full length and stops. The session is
  /// not recorded: cancelling is not completing.
  void resetCurrentPhase() {
    // Everything the cancelled row needs, read before the phase is reset.
    final endedAtMs = _clock().millisecondsSinceEpoch;
    final startedAtMs = _sessionStartedAtMs;
    final elapsedSec = _elapsedFocusSec(endedAtMs);
    final signals = _telemetry.freeze(endedAtMs: endedAtMs);
    final plannedForRow = plannedMinutes;
    final goalId = state.currentGoalId;
    final milestoneId = state.currentMilestoneId;
    final taskText = state.currentTask.trim();
    final segments = sessionSegments();

    timer.stopAt();
    _stopTicker();
    resetSegments();
    _clearTelemetry();
    _sessionStartedAtMs = null;
    _hardModeBroken = false;
    _leftAppAtMs = null;
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(alarm.cancel());
    unawaited(_clearPersisted());
    setCinemaMode(false);
    timer.resetTo(phaseTotalSec());
    _syncKeepAwake();
    _notifyFloatingTimer();
    _notify();

    // A cancellation is recorded only once it is worth recording: a press that
    // was a mistake leaves nothing behind, and anything past a minute is a real
    // signal that the user stopped. It is not a session: no XP, no goal
    // credit, no counter, no streak (#92).
    if (startedAtMs != null && elapsedSec >= _minimumEndedSessionSec) {
      unawaited(
        recordPomodoroSession(
          durationMinutes: (elapsedSec / 60).ceil().clamp(1, 360),
          plannedMinutes: plannedForRow,
          startedAt: DateTime.fromMillisecondsSinceEpoch(startedAtMs),
          goalId: goalId,
          milestoneId: milestoneId,
          taskText: taskText,
          endedReason: PomodoroSession.reasonCancelled,
          signals: signals,
          alreadyCountedMinutesInTodayStats: true,
          segments: segments,
        ),
      );
    }
  }

  /// The shortest a cancelled or abandoned session can be and still be worth a
  /// row: below this it is a mis-press, not behaviour.
  static const int _minimumEndedSessionSec = 60;

  /// Focus seconds this session has run, from the timer rather than from a
  /// wall-clock subtraction, so a pause does not inflate it.
  int _elapsedFocusSec(int nowMs) {
    final plannedSec = timer.sessionTotalSec;
    final endMs = timer.endTimeEpochMs;
    final remaining = timer.running && endMs != null
        ? PomodoroService.computeLiveSeconds(
            endTimeEpochMs: endMs,
            nowEpochMs: nowMs,
            overtime: overtimeApplies,
          )
        : timer.remainingSec;
    return (plannedSec - remaining).clamp(0, 24 * 3600);
  }

  /// The user chose to stop a hard-mode session, which forfeits its bonus.
  void markHardModeBroken() {
    if (_hardModeBroken) return;
    _hardModeBroken = true;
    _notify();
  }

  /// Keeps an idle focus phase in step with a changed Pomodoro length. A
  /// running or paused session keeps its own total.
  void syncPhaseLengthFromSettings() {
    if (timer.running || timer.endTimeEpochMs != null) return;
    if (timer.phase != PomodoroPhase.focus) return;
    if (timer.remainingSec != timer.sessionTotalSec) return;
    timer.resetTo(phaseTotalSec());
  }

  /// One-tap start: a fresh focus Pomodoro, from the beginning, running.
  void startFocusSessionNow() {
    resetSegments();
    _sessionStartedAtMs = null;
    timer.advanceTo(
      PomodoroPhase.focus,
      state.settings.focusMinutes * 60,
    );
    start();
  }

  // ---------- Telemetry ----------

  /// Starts the recorder and reads the session-start context a row needs and
  /// cannot reconstruct afterwards.
  void _beginTelemetry(int nowMs) {
    _telemetry.begin(atMs: nowMs);
    _sessionsTodayBefore = state.pomodorosToday;
    _focusMinutesTodayBefore = state.focusMinutesToday;
    final started = DateTime.fromMillisecondsSinceEpoch(nowMs);
    _utcOffsetMinAtStart = started.timeZoneOffset.inMinutes;
    _platformAtStart = _platformName();
  }

  /// Drops the recorder and the session-start context together, so a later
  /// session cannot inherit the previous one's counters or its "before" values.
  void _clearTelemetry() {
    _telemetry.clear();
    _sessionsTodayBefore = null;
    _focusMinutesTodayBefore = null;
    _utcOffsetMinAtStart = null;
    _platformAtStart = null;
    _appInBackground = false;
  }

  String? _platformName() {
    final caps = dependencies.capabilities;
    if (caps.isAndroid) return 'android';
    if (caps.isWindows) return 'windows';
    if (caps.isIOS) return 'ios';
    if (caps.isMacOS) return 'macos';
    if (caps.isLinux) return 'linux';
    return null;
  }

  /// The desktop window lost focus or was minimised.
  ///
  /// This is not away time: a desktop user studies in other windows with the
  /// app behind them. It is still evidence, so it goes in its own column.
  void noteWindowUnfocused({int? atMs}) {
    if (!dependencies.capabilities.isDesktop) return;
    _telemetry.unfocusedStart(atMs: atMs);
  }

  /// The desktop window is back in front.
  void noteWindowFocused({int? atMs}) {
    if (!dependencies.capabilities.isDesktop) return;
    _telemetry.unfocusedEnd(atMs: atMs);
  }

  // ---------- The tick ----------

  /// Runs [tickInterval] until the phase ends or the session stops. Calling it
  /// again while one is already scheduled does nothing, so a surface that
  /// starts the session twice cannot get two loops.
  void _startTicker() {
    if (_disposed || _ticker != null) return;
    _ticker = Timer.periodic(tickInterval, (_) => _onTick());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Re-reads the wall clock: credits focus minutes, repaints, and finishes the
  /// phase when the clock reaches the end time.
  ///
  /// With overtime on, reaching the end does not finish anything: the number
  /// keeps going past zero, the session keeps running, and the only thing that
  /// happens at that instant is the cue the user hears.
  void _onTick() {
    if (_disposed) return;
    final endMs = timer.endTimeEpochMs;
    if (!timer.running || endMs == null) return;
    final nowMs = _clock().millisecondsSinceEpoch;
    final overtime = overtimeApplies;
    final wasCountingDown = timer.remainingSec > 0;
    final newRemaining = PomodoroService.computeLiveSeconds(
      endTimeEpochMs: endMs,
      nowEpochMs: nowMs,
      overtime: overtime,
    );

    if (timer.phase == PomodoroPhase.focus) {
      final deltaMin = timer.creditFocusMinutes(
        newRemaining,
        allowOvertime: overtime,
      );
      if (deltaMin > 0) unawaited(addFocusStats(deltaMin, false));
    }

    if (newRemaining <= 0) {
      if (!overtime) {
        unawaited(completeCurrentPhase());
        return;
      }
      // The cue at zero, once: the sound and the haptic that used to announce
      // the end of the session now only say the planned time is up.
      if (wasCountingDown) feedback.success();
    }
    if (newRemaining == timer.remainingSec) return;
    if (newRemaining >= 1 && newRemaining <= 3) feedback.tick();
    timer.setRemaining(newRemaining);
    _notifyFloatingTimer();
    _notify();
  }

  /// Finishes the current phase: stops the clock, advances to the next phase,
  /// records the focus session and tells the surfaces what happened.
  ///
  /// This is the phase reaching its planned end, which with overtime off is the
  /// only way a phase can end. A second call while the first is still recording
  /// is ignored, so a late tick and a surface's stop button cannot record one
  /// session twice.
  Future<void> completeCurrentPhase() => _finishPhase(endedByUser: false);

  /// Ends the focus session on the user's word and records it exactly once.
  ///
  /// With overtime on nothing else can end a focus phase, so this is where the
  /// session's length becomes real: [PomodoroService.elapsedMinutes] counts the
  /// minutes actually spent (rounded up, and including the overtime) while
  /// `planned_minutes` keeps the length the phase was planned for. Ending a
  /// second time is a no-op: the first end already advanced the phase, so there
  /// is no session in progress left to record.
  Future<void> endSession() async {
    if (!sessionInProgress) return;
    await _finishPhase(endedByUser: true);
  }

  Future<void> _finishPhase({required bool endedByUser}) async {
    if (_disposed || _completing) return;
    if (endedByUser && timer.phase != PomodoroPhase.focus) return;
    _completing = true;
    try {
      // Read the split before the timer rolls over to the next phase: advancing
      // resets the logged focus minutes it is measured against.
      final splitSegments = sessionSegments();
      resetSegments();
      timer.stopAt();
      _stopTicker();

      final finished = timer.phase;
      final effectiveHard = effectiveHardMode && !_hardModeBroken;
      _hardModeBroken = false;
      _leftAppAtMs = null;
      unawaited(HardModeService.stopScreenPinning());
      unawaited(HardModeService.stopForegroundTimer());
      unawaited(alarm.cancel());
      unawaited(_clearPersisted());

      final planned = plannedMinutes;
      final completedMinutes = endedByUser
          ? PomodoroService.elapsedMinutes(
              sessionTotalSec: timer.sessionTotalSec,
              remainingSec: timer.remainingSec,
            ).clamp(1, 360)
          : planned;
      // The instant the user started this focus phase. Null only when the
      // phase was never started through [start] (a snapshot written by a build
      // that did not record it), where the old subtraction is what is left.
      final beganAt =
          sessionStartedAt ??
          _clock().subtract(Duration(minutes: completedMinutes));
      _sessionStartedAtMs = null;
      final goalId = state.currentGoalId;
      final milestoneId = state.currentMilestoneId;
      final rawTask = state.currentTask.trim();
      final goalTitle = _goalTitle(goalId);
      final totalRounds = state.settings.pomodoroRounds;
      final completedRoundIndex = _focusDoneInCycle + 1;
      final next = PomodoroService.advance(
        finished: finished,
        focusDoneInCycle: _focusDoneInCycle,
        roundsPerCycle: totalRounds,
      );
      _focusDoneInCycle = next.focusDoneInCycle;
      timer.advanceTo(
        next.phase,
        PomodoroService.durationSeconds(
          next.phase,
          focusMinutes: state.settings.focusMinutes,
          shortBreakMinutes: state.settings.shortBreakMinutes,
          longBreakMinutes: state.settings.longBreakMinutes,
        ),
      );
      _syncKeepAwake();
      _notifyFloatingTimer();
      setCinemaMode(false);

      var xpEarned = 0;
      if (finished == PomodoroPhase.focus) {
        feedback.success();
        xpEarned = await recordPomodoroSession(
          durationMinutes: completedMinutes,
          plannedMinutes: planned,
          startedAt: beganAt,
          goalId: goalId,
          milestoneId: milestoneId,
          taskText: rawTask.isNotEmpty ? rawTask : (goalTitle ?? ''),
          isManual: false,
          hardMode: effectiveHard,
          alreadyCountedMinutesInTodayStats: true,
          // What the session measured while it ran, closed at the instant it
          // ended so an open pause or absence cannot accrue past it (#92).
          signals: _telemetry.freeze(
            endedAtMs: _clock().millisecondsSinceEpoch,
          ),
          segments: splitSegments,
        );
        _clearTelemetry();
      } else {
        feedback.success();
        feedback.breakEnd();
      }

      _notify();
      if (!_completions.isClosed) {
        _completions.add(
          PomodoroCompletion(
            finishedPhase: finished,
            nextPhase: next.phase,
            durationMinutes: completedMinutes,
            xpEarned: xpEarned,
            cycleCompleted: next.cycleCompleted,
            roundIndex: completedRoundIndex.clamp(1, totalRounds),
            nextRoundIndex: (_focusDoneInCycle + 1).clamp(1, totalRounds),
            totalRounds: totalRounds,
            goalId: goalId,
            milestoneId: milestoneId,
            taskText: rawTask,
            hardMode: effectiveHard,
            startedAt: beganAt,
          ),
        );
      }
    } finally {
      _completing = false;
    }
  }

  String? _goalTitle(String? goalId) {
    if (goalId == null) return null;
    for (final g in state.goals) {
      if (g.id == goalId) return g.title;
    }
    return null;
  }

  // ---------- Subtask stretches ----------

  /// Banks the minutes spent on the subtask on screen so the next stretch is
  /// counted from now on, against whatever subtask comes next.
  void closeActiveSegment() {
    final minutes = segmentMinutes;
    if (minutes > 0) {
      _closedSegments.add(
        PomodoroSegment(
          goalId: state.currentGoalId,
          milestoneId: state.currentMilestoneId,
          minutes: minutes,
        ),
      );
    }
    _segmentStartLoggedMinutes = timer.loggedFocusMinutes;
    _notify();
  }

  /// Every stretch of the running session, the one on screen included.
  List<PomodoroSegment> sessionSegments() {
    final segments = <PomodoroSegment>[..._closedSegments];
    final minutes = segmentMinutes;
    if (minutes > 0) {
      segments.add(
        PomodoroSegment(
          goalId: state.currentGoalId,
          milestoneId: state.currentMilestoneId,
          minutes: minutes,
        ),
      );
    }
    return segments;
  }

  void resetSegments() {
    _closedSegments.clear();
    _segmentStartLoggedMinutes = 0;
  }

  // ---------- Lifecycle ----------

  /// The window went away (tray, minimised, backgrounded). The countdown keeps
  /// running; this only makes sure the pieces that outlive the widget tree are
  /// in place.
  Future<void> handleAppPaused() async {
    // Set before the first await: the screen check below is asynchronous, and
    // a user who comes straight back runs `handleAppResumed` before this
    // finishes. Without this flag the away stretch would open after the app
    // was already back, and stay open until the session ended.
    _appInBackground = true;
    if (timer.running) _startForegroundTimer();
    await _persist();
    await _noteLeftApp();
    // Away is Android only: the app went to the background with the screen
    // still on. A locked or sleeping device is not away, and desktop has no
    // away at all, so those rows keep `away_count` and `away_sec` null (#92).
    if (dependencies.capabilities.isAndroid &&
        timer.running &&
        sessionInProgress) {
      final screenOn = await HardModeService.isScreenInteractive();
      if (screenOn && _appInBackground) {
        _telemetry.awayStart(atMs: _clock().millisecondsSinceEpoch);
      }
    }
  }

  /// The window is back. Rolls the cycle counter on a new day, notices a hard
  /// mode session that was left, and applies anything the notification asked
  /// for while the app was away.
  ///
  /// Returns true when hard mode was broken, so the caller can say so.
  Future<bool> handleAppResumed() async {
    _appInBackground = false;
    _telemetry.awayEnd();
    _telemetry.unfocusedEnd();
    _rollCycleDate();
    final broke = _checkHardModeAway();
    final handled = await consumeForegroundTimerAction();
    if (!handled) _onTick();
    return broke;
  }

  void _rollCycleDate() {
    final todayKey = formatDateKey(_clock());
    if (todayKey == _cycleDateKey) return;
    _cycleDateKey = todayKey;
    _focusDoneInCycle = 0;
    _notify();
  }

  Future<void> _noteLeftApp() async {
    if (!(effectiveHardMode && sessionInProgress)) return;
    final pausedAt = _clock().millisecondsSinceEpoch;
    final screenOn = await HardModeService.isScreenInteractive();
    if (screenOn && effectiveHardMode && sessionInProgress) {
      _leftAppAtMs = pausedAt;
    }
  }

  bool _checkHardModeAway() {
    if (!(effectiveHardMode && sessionInProgress) || _leftAppAtMs == null) {
      return false;
    }
    final awaySec = (_clock().millisecondsSinceEpoch - _leftAppAtMs!) ~/ 1000;
    _leftAppAtMs = null;
    if (awaySec <= 5 || _hardModeBroken) return false;
    _hardModeBroken = true;
    _notify();
    return true;
  }

  // ---------- Persistence ----------

  /// Keeps the session across a restart, including the subtask split.
  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isPausedMidSession = timer.isPausedMidSession;
      if (!timer.running && timer.endTimeEpochMs == null && !isPausedMidSession) {
        await prefs.remove(_activePomoKey);
        return;
      }
      await prefs.setString(
        _activePomoKey,
        jsonEncode({
          'running': timer.running,
          'endTimeEpochMs': timer.endTimeEpochMs,
          // Negative while the session runs past its end, so a restart during
          // overtime resumes the count-up instead of inventing a fresh phase.
          'remainingSec': timer.remainingSec,
          'sessionTotalSec': timer.sessionTotalSec,
          'loggedFocusMinutes': timer.loggedFocusMinutes,
          // The instant the session began, so a session that outlives the
          // process still carries its real start, plus what it was working on.
          'sessionStartedAtMs': _sessionStartedAtMs,
          'goalId': state.currentGoalId,
          'milestoneId': state.currentMilestoneId,
          'taskText': state.currentTask.trim(),
          'phaseIndex': timer.phase.index,
          'focusDoneInCycle': _focusDoneInCycle,
          'cycleDate': _cycleDateKey,
          'hardMode': effectiveHardMode,
          'hardModeBroken': _hardModeBroken,
          'segments': _closedSegments.map((s) => s.toJson()).toList(),
          'segmentStartLoggedMinutes': _segmentStartLoggedMinutes,
        }),
      );
    } catch (_) {
      // Ignore persistence errors; the in-memory session still works.
    }
  }

  Future<void> _clearPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_activePomoKey);
    } catch (_) {}
  }

  /// Restores a session that was running (or paused) when the app last closed,
  /// and resumes ticking it if it was running.
  Future<void> restorePersistedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_activePomoKey);
      if (raw == null) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final wasRunning = map['running'] == true;
      final savedEndMs = (map['endTimeEpochMs'] as num?)?.toInt();
      final savedRemSec = (map['remainingSec'] as num?)?.toInt() ?? 0;
      final restoredTotal =
          (map['sessionTotalSec'] as num?)?.toInt() ?? phaseTotalSec();
      final isPausedSaved =
          !wasRunning && savedRemSec != 0 && savedRemSec < restoredTotal;
      if ((!wasRunning || savedEndMs == null) && !isPausedSaved) return;

      final phaseIdx = (map['phaseIndex'] as num?)?.toInt() ?? 0;
      final restoredPhase = PomodoroPhase
          .values[phaseIdx.clamp(0, PomodoroPhase.values.length - 1)];
      final savedCycleDate = map['cycleDate'] as String?;
      final restoredCycle = savedCycleDate == formatDateKey(_clock())
          ? (map['focusDoneInCycle'] as num?)?.toInt() ?? 0
          : 0;
      final restoredLogged = (map['loggedFocusMinutes'] as num?)?.toInt() ?? 0;
      final restoredHardMode = map['hardMode'] == true;
      final restoredHardBroken = map['hardModeBroken'] == true;
      final restoredSegments = decodePomodoroSegments(map['segments']);
      final restoredSegmentStart =
          (map['segmentStartLoggedMinutes'] as num?)?.toInt() ?? 0;
      final restoredStartMs = (map['sessionStartedAtMs'] as num?)?.toInt();

      if (_disposed) return;
      final resumed = wasRunning && savedEndMs != null;
      final nowMs = _clock().millisecondsSinceEpoch;
      // Overtime in flight is not an interrupted session. The end time went by
      // while the app was away, but the phase was never meant to stop there, so
      // the honest restore is to resume and let the count-up measure the gap
      // (#92 §8.2 is the same trap one field over, for the start time).
      final overtimeResumable =
          state.settings.overtimeEnabled &&
          restoredPhase == PomodoroPhase.focus;
      if (wasRunning &&
          savedEndMs != null &&
          savedEndMs <= nowMs &&
          !overtimeResumable) {
        // The snapshot says the phase was running and its end time is already
        // behind us: the app was not running when that end arrived, so it never
        // saw the session finish. Completing it here would stamp the row with a
        // start derived from "now" and claim a session that never happened.
        await _closeInterruptedSession(
          startedAtMs: restoredStartMs ?? savedEndMs - restoredTotal * 1000,
          focusedMinutes: restoredLogged,
          plannedMinutes: (restoredTotal / 60).round().clamp(1, 360),
          goalId: map['goalId'] as String?,
          milestoneId: map['milestoneId'] as String?,
          taskText: (map['taskText'] as String?) ?? '',
          segments: restoredSegments,
        );
        return;
      }
      _focusDoneInCycle = restoredCycle;
      _sessionStartedAtMs = restoredStartMs;
      _hardMode = dependencies.capabilities.effectiveHardMode(restoredHardMode);
      _hardModeBroken = restoredHardBroken;
      _closedSegments
        ..clear()
        ..addAll(restoredSegments);
      _segmentStartLoggedMinutes = restoredSegmentStart.clamp(
        0,
        restoredLogged,
      );
      timer.restore(
        phase: restoredPhase,
        sessionTotalSec: restoredTotal,
        // A paused session keeps its own number, including a negative one: a
        // session paused in overtime comes back paused in overtime.
        remainingSec: resumed || savedRemSec < 0
            ? savedRemSec
            : savedRemSec.clamp(1, restoredTotal),
        loggedFocusMinutes: restoredLogged,
        endTimeEpochMs: resumed ? savedEndMs : null,
      );
      if (resumed) {
        setCinemaMode(true);
        _syncKeepAwake();
        _notifyFloatingTimer();
        _startTicker();
        _onTick();
      } else {
        _syncKeepAwake();
        _notifyFloatingTimer();
      }
      _notify();
    } catch (_) {
      // Ignore malformed state.
    }
  }

  /// Closes a session the app was killed in the middle of.
  ///
  /// The snapshot said the phase was running and its end time is already in the
  /// past, so the app never saw it finish. The row keeps the instant the session
  /// really began and the minutes that were actually credited before the app
  /// went away, and it is recorded as not completed: no XP, and it does not
  /// count as a Pomodoro. A session that was killed before its first whole
  /// minute was credited leaves no row at all.
  Future<void> _closeInterruptedSession({
    required int startedAtMs,
    required int focusedMinutes,
    required int plannedMinutes,
    required String? goalId,
    required String? milestoneId,
    required String taskText,
    required List<PomodoroSegment> segments,
  }) async {
    await _clearPersisted();
    resetSegments();
    _sessionStartedAtMs = null;
    timer.advanceTo(PomodoroPhase.focus, phaseTotalSec());
    setCinemaMode(false);
    _syncKeepAwake();
    _notifyFloatingTimer();
    if (focusedMinutes < 1) {
      _notify();
      return;
    }
    await recordPomodoroSession(
      durationMinutes: focusedMinutes,
      plannedMinutes: plannedMinutes,
      startedAt: DateTime.fromMillisecondsSinceEpoch(startedAtMs),
      goalId: goalId,
      milestoneId: milestoneId,
      taskText: taskText,
      endedReason: PomodoroSession.reasonAbandoned,
      // The ticks already credited these minutes to today's counters; crediting
      // them again here would count the same work twice.
      alreadyCountedMinutesInTodayStats: true,
      segments: segments,
    );
    _notify();
  }

  /// Applies a start/pause/cancel the notification's actions asked for while
  /// the app was away. Returns true when one was consumed.
  Future<bool> consumeForegroundTimerAction() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final raw = prefs.getString(_foregroundActionKey);
      if (raw == null || raw.trim().isEmpty) return false;
      await prefs.remove(_foregroundActionKey);
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final action = (map['action'] as String?) ?? '';
      final remSec = (map['remainingSec'] as num?)?.toInt() ?? timer.remainingSec;
      final newEndMs = (map['endTimeMs'] as num?)?.toInt() ?? 0;
      // When the user actually tapped the action, written by the service. The
      // app can consume the action minutes later, so the pause has to be
      // measured where it happened rather than where the app noticed it. A
      // missing stamp, or one ahead of this clock, falls back to now (#127).
      final actionAtMs = (map['ts'] as num?)?.toInt() ?? 0;
      final nowMs = _clock().millisecondsSinceEpoch;
      final atMs = actionAtMs > 0 && actionAtMs <= nowMs ? actionAtMs : nowMs;

      if (action == 'cancel') {
        resetCurrentPhase();
        return true;
      }

      if (action == 'pause') {
        // The same call the in-app pause makes, so a pause taken from the shade
        // is counted, timed and cuts the longest run like any other (#127).
        _telemetry.pause(atMs: atMs);
        timer.stopAt();
        _stopTicker();
        _leftAppAtMs = null;
        unawaited(HardModeService.stopScreenPinning());
        unawaited(alarm.cancel());
        // A negative remaining is overtime, and it has to survive the pause:
        // clamping it up to one second would drop a session that is two
        // minutes past its end back to the edge of zero (#112).
        timer.setRemaining(
          remSec < 0
              ? remSec
              : remSec.clamp(
                  1,
                  timer.sessionTotalSec > 0 ? timer.sessionTotalSec : 7200,
                ),
        );
        _syncKeepAwake();
        unawaited(_persist());
        _notifyFloatingTimer();
        _notify();
        return true;
      }

      // During overtime the service's end time is already in the past, and
      // that is the anchor the count-up runs from, so a resume there is not
      // stale: it is the normal case (#112). Only a countdown whose end time
      // has gone by is ignored.
      if (action == 'resume' && (newEndMs > nowMs || overtimeApplies)) {
        // Back from the pause, measured from the tap that resumed it.
        _telemetry.resume(atMs: atMs);
        final computedRem = PomodoroService.computeLiveSeconds(
          endTimeEpochMs: newEndMs,
          nowEpochMs: nowMs,
          overtime: overtimeApplies,
        );
        timer.restore(
          phase: timer.phase,
          sessionTotalSec: timer.sessionTotalSec,
          remainingSec: computedRem,
          loggedFocusMinutes: timer.loggedFocusMinutes,
          endTimeEpochMs: newEndMs,
        );
        _syncKeepAwake();
        unawaited(_persist());
        _scheduleAlarm();
        _startTicker();
        _notifyFloatingTimer();
        _notify();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  // ---------- Effects ----------

  void _syncKeepAwake() {
    unawaited(_keepAwake.sync(shouldKeepAwake: timer.running || _aodActive));
  }

  /// The end-of-phase notification, so a phase that ends in the tray still
  /// tells the user.
  void _scheduleAlarm() {
    final endMs = timer.endTimeEpochMs;
    if (endMs == null) return;
    unawaited(
      alarm.schedule(
        endTime: DateTime.fromMillisecondsSinceEpoch(endMs),
        phase: timer.phase,
        taskTitle: state.currentTask,
        showOngoing: !state.settings.foregroundTimerServiceEnabled,
        soundKey: state.settings.notificationSoundKey,
        plannedMinutes: plannedMinutes,
        overtime: overtimeApplies,
      ),
    );
  }

  /// The Android foreground service that keeps the countdown alive under
  /// battery optimisation. Inert everywhere else.
  void _startForegroundTimer() {
    final endMs = timer.endTimeEpochMs;
    if (endMs == null) return;
    if (!state.settings.foregroundTimerServiceEnabled) return;
    final isFocus = timer.phase == PomodoroPhase.focus;
    final cleanTask = state.currentTask.trim();
    final title = isFocus
        ? (cleanTask.isNotEmpty ? '🍅 تركيز: $cleanTask' : '🍅 جلسة تركيز جارية')
        : '☕ استراحة جارية';
    final body = isFocus
        ? 'المؤقت يعمل في الخلفية — يمكنك الإيقاف أو الإلغاء من هنا'
        : 'استعد للجلسة القادمة';
    unawaited(
      HardModeService.startForegroundTimer(
        endTimeEpochMs: endMs,
        title: title,
        body: body,
        totalSec: timer.sessionTotalSec,
        // The native service has no idea the session can run past its end: it
        // is given an end time and counts down to it. Passing the setting is
        // what lets it count up instead of freezing at 00:00 (#112).
        overtime: overtimeApplies,
      ),
    );
  }

  /// Repaints the floating timer pill from the current goal, subtask and task.
  /// Surfaces call this after they change one of them mid-session.
  void refreshFloatingTimer() => _notifyFloatingTimer();

  /// Publishes the countdown to the floating timer pill and the tray.
  void _notifyFloatingTimer() {
    final goalTitle = _goalTitle(state.currentGoalId);
    final milestoneText = _milestoneText(state.currentMilestoneId);
    final task = state.currentTask.trim();
    final taskLabel = milestoneText != null
        ? '${goalTitle ?? ''} • $milestoneText'
        : (goalTitle ?? (task.isNotEmpty ? task : 'جلسة تركيز'));
    updateFloatingTimer(
      running: timer.running,
      remainingSec: timer.remainingSec,
      phaseLabel: PomodoroService.phaseLabelArabic(timer.phase),
      taskLabel: taskLabel,
    );
  }

  String? _milestoneText(String? milestoneId) {
    if (milestoneId == null) return null;
    for (final g in state.goals) {
      for (final m in g.milestones) {
        if (m.id == milestoneId) return m.text;
      }
    }
    return null;
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  /// Stops the ticker once and drops every effect the session was holding.
  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _stopTicker();
    unawaited(_keepAwake.release());
    unawaited(alarm.cancel());
    if (timer.running) unawaited(HardModeService.stopForegroundTimer());
    if (!_completions.isClosed) _completions.close();
    super.dispose();
  }
  void setCinemaMode(bool active) {
    if (state.cinemaMode == active) return;
    state.cinemaMode = active;
    if (active) state.timerMinimized = false;
    hooks.onChanged();
  }

  void updateFloatingTimer({
    required bool running,
    required int remainingSec,
    required String phaseLabel,
    required String taskLabel,
  }) {
    final prevRunning = state.activeTimerRunning;
    final prevMinimized = state.timerMinimized;
    final structuralChange =
        state.activeTimerRunning != running ||
        state.activeTimerPhaseLabel != phaseLabel ||
        state.activeTimerTaskLabel != taskLabel;
    state.activeTimerRunning = running;
    state.activeTimerPhaseLabel = phaseLabel;
    state.activeTimerTaskLabel = taskLabel;
    if (!running) {
      state.timerMinimized = false;
    }
    if (state.floatingTimerRemainingSec.value != remainingSec) {
      state.floatingTimerRemainingSec.value = remainingSec;
    }
    if (!prevRunning && running && remainingSec > 0) {
      unawaited(
        suppressHourlyUntil(
          _clock().add(Duration(seconds: remainingSec + 60)),
        ),
      );
    }
    if (structuralChange || prevMinimized != state.timerMinimized) {
      hooks.onChanged();
    }
  }

  /// Suppresses hourly check-up notifications until [muteUntil] (e.g. while
  /// the user is actively inside the app or running a Pomodoro session).
  Future<void> suppressHourlyUntil(DateTime muteUntil) async {
    await dependencies.reminders.scheduleHourlyReminders(
      state.settings,
      busyHours: busyHoursFor(state.todayCalendarEvents),
      muteUntil: muteUntil,
    );
  }

  void minimizeTimer() {
    if (!state.activeTimerRunning) return;
    state.timerMinimized = true;
    state.cinemaMode = false;
    hooks.onChanged();
  }

  void restoreFullTimer() {
    if (!state.activeTimerRunning) return;
    state.timerMinimized = false;
    state.tabIndex = 0;
    state.cinemaMode = true;
    hooks.onChanged();
  }

  Future<void> addFocusStats(int addMinutes, bool completedPomodoro) async {
    state.focusMinutesToday += addMinutes;
    if (completedPomodoro) {
      state.pomodorosToday += 1;
      state.settings = state.settings.copyWith(
        totalPomodoros: state.settings.totalPomodoros + 1,
      );
      await dependencies.settings.saveSettings(state.settings);
    }
    hooks.onChanged();
    await dependencies.settings.saveTodayStats(
      state.focusMinutesToday,
      state.pomodorosToday,
    );
    try {
      await hooks.refreshWidgets();
    } catch (e, st) {
      logError('updateWidget', e, st);
    }
  }

  /// Records a completed (or manually logged) Pomodoro session, credits the
  /// elapsed minutes to the selected Goal and Subtask (Milestone), updates
  /// daily/lifetime stats, and returns the XP earned.
  ///
  /// [startedAt] is the instant the session really began. The live path passes
  /// the instant captured when the user pressed start; a caller that cannot
  /// know it (a manual log) falls back to "it ran [durationMinutes] up to now".
  /// [plannedMinutes] is the length the phase was planned for, which a session
  /// that ran past its end no longer equals; it is null for a hand-logged row.
  /// [endedReason] says how the session ended, and it decides what the row is:
  /// `completed` and `manual` are sessions the user actually has, while
  /// `cancelled` and `abandoned` are recorded for the dataset and credited
  /// nowhere (#92). It defaults to the honest reading of the other arguments
  /// rather than to `completed`, so a hand-logged row cannot claim to be a
  /// finished live phase by forgetting an argument.
  ///
  /// [signals] are what the running session measured. Null means nothing was
  /// measured: a hand-logged row, or a session the process died in the middle
  /// of. The row then carries nulls, never zeros.
  Future<int> recordPomodoroSession({
    required int durationMinutes,
    int? plannedMinutes,
    DateTime? startedAt,
    String? goalId,
    String? milestoneId,
    String taskText = '',
    String? dateKey,
    bool isManual = false,
    bool hardMode = false,
    String? endedReason,
    SessionSignals? signals,
    bool alreadyCountedMinutesInTodayStats = false,
    List<PomodoroSegment> segments = const [],
  }) async {
    final reason = endedReason ??
        (isManual
            ? PomodoroSession.reasonManual
            : PomodoroSession.reasonCompleted);
    // One question decides every credit below. A cancelled or abandoned row is
    // not a session: it earns no XP, credits no goal and moves no counter.
    final countsAsSession = reason == PomodoroSession.reasonCompleted ||
        reason == PomodoroSession.reasonManual;
    final safeMin = durationMinutes.clamp(1, 360);
    final effectiveHardMode = dependencies.capabilities.effectiveHardMode(
      hardMode,
    );
    final endedAt = _clock();
    // Stamp the session with the instant it began. Only a caller that cannot
    // know that falls back to subtracting the duration from now: that
    // subtraction is late by any paused time, which moves a session across an
    // hour boundary and, near midnight, into the wrong day.
    final beganAt =
        startedAt ?? pomodoroSessionWindow(endedAt, safeMin).startedAt;
    final todayKey = formatDateKey(endedAt);
    // A session belongs to the day and hour it started in, so one that runs
    // past midnight is still filed under the day the user actually studied.
    final sessionDate = dateKey ?? formatDateKey(beganAt);
    // A hand-logged session, one the app was killed in the middle of and one
    // the user stopped early are not completed Pomodoros: they earn no XP and
    // are not counted as one.
    final completedPomodoro = !isManual && countsAsSession;
    final xpEarned = completedPomodoro
        ? StreakService.calculatePomodoroXp(
            durationMinutes: safeMin,
            hardMode: effectiveHardMode,
            currentStreak: state.streakSummary.currentStreak,
          )
        : 0;

    final session = PomodoroSession(
      id: PomodoroService.newSessionId(),
      date: sessionDate,
      startedAt: beganAt.millisecondsSinceEpoch,
      durationMinutes: safeMin,
      plannedMinutes: plannedMinutes?.clamp(1, 360),
      goalId: goalId,
      milestoneId: milestoneId,
      taskText: taskText.trim(),
      // `is_manual` is the column every reader already understands as "this row
      // is not a completed live phase". A cancelled or abandoned row sets it
      // too, so a reader that has not been taught about `ended_reason` yet
      // still leaves it out of the XP, quest and achievement counts.
      isManual: isManual || !countsAsSession,
      pauseCount: signals?.pauseCount,
      totalPauseSec: signals?.totalPauseSec,
      // Away is measured on Android only. On desktop the column stays null
      // rather than 0, because "this platform cannot see it" and "the user was
      // never away" are different facts and only `platform` tells them apart.
      awayCount:
          signals == null || !dependencies.capabilities.isAndroid
              ? null
              : signals.awayCount,
      awaySec: signals == null || !dependencies.capabilities.isAndroid
          ? null
          : signals.awaySec,
      endedReason: reason,
      localHour: beganAt.hour,
      dayOfWeek: beganAt.weekday,
      telemetrySource: isManual
          ? PomodoroSession.sourceManual
          : PomodoroSession.sourceLive,
      longestFocusSec: signals?.longestFocusSec,
      timeToFirstPauseSec: signals?.timeToFirstPauseSec,
      sessionsTodayBefore: isManual ? null : _sessionsTodayBefore,
      focusMinutesTodayBefore: isManual ? null : _focusMinutesTodayBefore,
      utcOffsetMin: _utcOffsetMinAtStart ?? beganAt.timeZoneOffset.inMinutes,
      telemetryVersion: PomodoroSession.telemetryVersionCurrent,
      // The mirror image: unfocused time exists only where a window can lose
      // focus.
      unfocusedSec:
          signals == null || !dependencies.capabilities.isDesktop
              ? null
              : signals.unfocusedSec,
      platform: _platformAtStart ?? _platformName(),
      xpEarned: xpEarned,
      hardMode: effectiveHardMode,
      segments: segments.where((s) => s.minutes > 0).toList(),
    );
    await dependencies.data.insertPomodoroSession(session);

    // Credit the minutes to the goals and subtasks they were spent on. A
    // session that switched subtasks mid-way hands each stretch to the subtask
    // that was on screen for it. A row that is not a session credits nothing:
    // it never earned those minutes, so there is nothing to give.
    final attribution = countsAsSession
        ? pomodoroAttribution(
      totalMinutes: safeMin,
      segments: session.segments,
            goalId: goalId,
            milestoneId: milestoneId,
          )
        : (byGoal: <String, int>{}, byMilestone: <String, int>{});
    for (final entry in attribution.byGoal.entries) {
      final idx = state.goals.indexWhere((g) => g.id == entry.key);
      if (idx < 0) continue;
      final g = state.goals[idx];
      final newMin = g.totalLoggedMinutes + entry.value;
      final updatedMilestones = g.milestones
          .map(
            (m) => attribution.byMilestone.containsKey(m.id)
                ? m.copyWith(
                    spentMinutes:
                        m.spentMinutes + attribution.byMilestone[m.id]!,
                  )
                : m,
          )
          .toList();
      await dependencies.data.upsertGoal(
        g.copyWith(
          loggedMinutes: newMin,
          loggedHours: newMin ~/ 60,
          lastWorkedDate: sessionDate,
          milestones: updatedMilestones,
        ),
      );
    }

    if (sessionDate == todayKey && countsAsSession) {
      if (!alreadyCountedMinutesInTodayStats) {
        state.focusMinutesToday += safeMin;
      }
      // A cancelled or abandoned session is not one more Pomodoro, and it does
      // not touch today's counters at all.
      state.pomodorosToday += 1;
      await dependencies.settings.saveTodayStats(
        state.focusMinutesToday,
        state.pomodorosToday,
      );
    }

    if (completedPomodoro) {
      state.settings = state.settings.copyWith(
        totalPomodoros: state.settings.totalPomodoros + 1,
      );
      await dependencies.settings.saveSettings(state.settings);
    }

    state.goals = await dependencies.data.getAllGoals();
    state.pomodoroSessions = await dependencies.data.getAllPomodoroSessions();
    hooks.onChanged();
    hooks.scheduleCloudSync();
    unawaited(hooks.syncStreakRiskReminder());

    try {
      await hooks.refreshWidgets();
    } catch (e, st) {
      logError('updateWidgetAfterPomo', e, st);
    }
    return xpEarned;
  }

  Future<void> deletePomodoroSession(PomodoroSession session) async {
    await dependencies.data.deletePomodoroSession(session.id);

    if (!session.countsAsSession) {
      // A cancelled or abandoned row credited nothing when it was written, so
      // deleting it must take nothing back: subtracting here would strip real
      // minutes off a goal and off today's counters (#92).
      state.goals = await dependencies.data.getAllGoals();
      state.pomodoroSessions = await dependencies.data.getAllPomodoroSessions();
      hooks.onChanged();
      unawaited(hooks.refreshWidgets());
      hooks.showSnack('تم حذف الجلسة من السجل');
      return;
    }

    // Take the minutes back off the same goals and subtasks they went to.
    final attribution = pomodoroAttribution(
      totalMinutes: session.durationMinutes,
      segments: session.segments,
      goalId: session.goalId,
      milestoneId: session.milestoneId,
    );
    for (final entry in attribution.byGoal.entries) {
      final idx = state.goals.indexWhere((g) => g.id == entry.key);
      if (idx < 0) continue;
      final g = state.goals[idx];
      final newMin = (g.totalLoggedMinutes - entry.value).clamp(0, 6000000);
      final updatedMilestones = g.milestones
          .map(
            (m) => attribution.byMilestone.containsKey(m.id)
                ? m.copyWith(
                    spentMinutes:
                        (m.spentMinutes - attribution.byMilestone[m.id]!)
                            .clamp(0, 6000000),
                  )
                : m,
          )
          .toList();
      await dependencies.data.upsertGoal(
        g.copyWith(
          loggedMinutes: newMin,
          loggedHours: newMin ~/ 60,
          milestones: updatedMilestones,
        ),
      );
    }

    final todayKey = formatDateKey(_clock());
    if (session.date == todayKey) {
      state.focusMinutesToday =
          (state.focusMinutesToday - session.durationMinutes).clamp(0, 100000);
      state.pomodorosToday = (state.pomodorosToday - 1).clamp(0, 10000);
      await dependencies.settings.saveTodayStats(
        state.focusMinutesToday,
        state.pomodorosToday,
      );
    }
    if (!session.isManual && state.settings.totalPomodoros > 0) {
      state.settings = state.settings.copyWith(
        totalPomodoros: (state.settings.totalPomodoros - 1).clamp(0, 1000000),
      );
      await dependencies.settings.saveSettings(state.settings);
    }

    state.goals = await dependencies.data.getAllGoals();
    state.pomodoroSessions = await dependencies.data.getAllPomodoroSessions();
    hooks.onChanged();
    unawaited(hooks.refreshWidgets());
    hooks.showSnack('تم حذف الجلسة من السجل');
  }

  Future<void> applyAdaptivePomodoro(int focusMin, int breakMin) async {
    await hooks.updateSettings(
      state.settings.copyWith(
        focusMinutes: focusMin,
        shortBreakMinutes: breakMin,
      ),
    );
    hooks.showSnack(
      'تم تعديل البومودورو تلقائياً: $focusMin د تركيز / $breakMin د راحة ✓',
    );
  }
}
