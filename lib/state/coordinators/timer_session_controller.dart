import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../services/active_session_service.dart';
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

/// This device's role for the single account-wide active Pomodoro session.
enum CrossDeviceSessionRole {
  /// No published remote session is currently attached to this device.
  local,

  /// This device holds the server lease and is the sole writer/ticker.
  owner,

  /// Another device holds the lease; this device mirrors its deadline read-only.
  follower,

  /// This device previously owned the session and yielded it to another device.
  yielded,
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
    this.heartbeatInterval = ActivePomodoroRecord.heartbeatInterval,
    this.handoffTimeout = ActivePomodoroRecord.handoffTimeout,
    ActiveSessionService? activeSession,
    TimerFeedback? feedback,
    PomodoroAlarm? alarm,
  }) : timer = PomodoroTimer(remainingSec: state.settings.focusMinutes * 60),
       _clock = clock ?? DateTime.now,
       _activeSession = activeSession ?? dependencies.activeSession,
       feedback = feedback ?? const SystemTimerFeedback(),
       alarm = alarm ?? const SystemPomodoroAlarm(),
       _keepAwake = KeepAwakeLease(dependencies.keepAwake);

  /// The live countdown shared by Full Mode, Mini Mode and the tray.
  final PomodoroTimer timer;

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

  /// How often the owner refreshes its server lease heartbeat.
  final Duration heartbeatInterval;

  /// How long a hand-off request waits before automatically resuming locally.
  final Duration handoffTimeout;

  final ActiveSessionService? _activeSession;

  final KeepAwakeLease _keepAwake;
  final StreamController<PomodoroCompletion> _completions =
      StreamController<PomodoroCompletion>.broadcast();

  static const String _activePomoKey = 'saaty_active_pomo_v1';
  static const String _foregroundActionKey = 'saaty_fgs_timer_action';

  Timer? _ticker;
  Timer? _heartbeatTimer;
  Timer? _handoffTimeoutTimer;
  Timer? _mirrorTimer;
  StreamSubscription<ActivePomodoroRecord>? _remoteUpdateSub;
  StreamSubscription<ActiveSessionConnectionState>? _remoteStateSub;
  StreamSubscription<void>? _remoteReconnectSub;
  bool _crossDeviceConnected = false;
  String? _connectedUserKey;
  String? _deviceId;
  CrossDeviceSessionRole _crossDeviceRole = CrossDeviceSessionRole.local;
  String? _remoteEndedPlatform;
  ActivePomodoroRecord? _remoteRecord;
  String? _sessionId;
  int _handoffCount = 0;
  bool _disposed = false;
  bool _completing = false;

  /// The user's hard-mode switch for this session, as the screen last set it.
  bool _hardMode = false;
  bool _hardModeBroken = false;
  int? _leftAppAtMs;

  /// The instant the app went to the background during a running session.
  ///
  /// Used on resume to prevent background time from accruing as overtime (#154):
  /// if the planned end passed while backgrounded, the session completes at its
  /// planned length with zero overtime; if it was already in foreground overtime
  /// before backgrounding, overtime freezes at this instant.
  int? _backgroundedAtMs;

  /// The instant the focus phase on screen actually began, captured when the
  /// user started it and carried in the persisted snapshot.
  ///
  /// The session row is stamped with this, never with `endedAt - duration`: a
  /// pause shifts that subtraction by the paused time, which moves a session
  /// across an hour boundary and, near midnight, into the wrong day.
  int? _sessionStartedAtMs;

  /// Focus rounds finished in the current cycle.
  int _focusDoneInCycle = 0;

  /// True when a focus phase has reached its planned end and the session is
  /// waiting for the user: extra time, the break, or skipping the break (#166).
  /// The clock is stopped while this is set, so nothing counts up unattended.
  bool _awaitingDecision = false;

  /// The day the cycle counter belongs to; it resets when the day turns over.
  late String _cycleDateKey = formatDateKey(_clock());

  /// Whether the AMOLED always-on view is up. It holds the screen awake
  /// alongside a running session.
  bool _aodActive = false;
  bool _flipClockFullScreen = false;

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
  bool get aodActive => _aodActive;
  bool get flipClockFullScreen => _flipClockFullScreen;
  bool get effectiveHardMode => dependencies.capabilities.effectiveHardMode(
    _hardMode,
  );

  int get focusDoneInCycle => _focusDoneInCycle;

  /// Whether the finished focus phase is waiting for the completion screen.
  bool get awaitingDecision => _awaitingDecision;

  /// This device's role in the account-wide live Pomodoro session.
  CrossDeviceSessionRole get crossDeviceRole => _crossDeviceRole;

  /// True when another device currently owns the active session.
  bool get isRemoteControlled =>
      _crossDeviceRole == CrossDeviceSessionRole.follower ||
      _crossDeviceRole == CrossDeviceSessionRole.yielded;

  bool get isFollower => _crossDeviceRole == CrossDeviceSessionRole.follower;
  bool get isYielded => _crossDeviceRole == CrossDeviceSessionRole.yielded;

  bool get isHandoffRequestedByMe =>
      _crossDeviceRole == CrossDeviceSessionRole.owner &&
      (_remoteRecord?.isHandoffRequested ?? false);

  bool get canAcceptRemoteHandoff =>
      _crossDeviceRole == CrossDeviceSessionRole.follower &&
      (_remoteRecord?.isHandoffRequested ?? false);

  bool get isRemoteLeaseStale =>
      isRemoteControlled &&
      (_remoteRecord?.isLeaseStale(_clock().millisecondsSinceEpoch) ?? false);

  /// How far past its planned end a running remote row may go, with no owner
  /// heartbeat, before this device stops treating it as a live session.
  ///
  /// Overtime is a live state: it means the owner is still sitting in the
  /// session. A row whose owner stopped heartbeating and whose end is already
  /// behind us is a session that ended on a device that went away, and the
  /// gap between its end and now is not time anyone spent focusing.
  static const int deadRemoteGraceMs = 5 * 60 * 1000;

  /// True when the followed row's planned end is far enough in the past that
  /// only an abandoned session can produce it.
  static bool _endedLongAgo(ActivePomodoroRecord record, int nowMs) {
    final endMs = (record.state['endTimeEpochMs'] as num?)?.toInt();
    if (endMs == null) return false;
    return nowMs - endMs > deadRemoteGraceMs;
  }

  /// A running remote row with a stale lease and an end long past: the owner
  /// is gone and the session is over, whatever the row still says.
  static bool _isDeadRemoteRow(ActivePomodoroRecord record, int nowMs) {
    if (record.isDeleted) return false;
    if (record.state['running'] != true) return false;
    if (!record.isLeaseStale(nowMs)) return false;
    return _endedLongAgo(record, nowMs);
  }

  /// Platform of the other device whose dead session this device let go of,
  /// or null when there is nothing to tell the user.
  String? get remoteEndedPlatform => _remoteEndedPlatform;

  void dismissRemoteEndedNote() {
    if (_remoteEndedPlatform == null) return;
    _remoteEndedPlatform = null;
    _notify();
  }

  String? get remoteOwnerPlatform => _remoteRecord?.ownerPlatform;
  int? get remoteOwnerHeartbeatAt => _remoteRecord?.ownerHeartbeatAt;
  ActivePomodoroRecord? get remoteActiveRecord => _remoteRecord;
  int get handoffCount => _handoffCount;
  String? get activeSessionId => _sessionId;

  bool get _canUseCrossDevice {
    if (_activeSession == null) return false;
    final s = state.settings;
    if (s.supabaseUrl.trim().isEmpty || s.supabaseAnonKey.trim().isEmpty) {
      return false;
    }
    if (s.syncUserId.trim().isEmpty || s.syncUserId.startsWith('u_')) {
      return false;
    }
    if (dependencies.clerk.isConfigured && !dependencies.clerk.isSignedIn) {
      return false;
    }
    return true;
  }

  bool get canRequestHandoff =>
      (_crossDeviceRole == CrossDeviceSessionRole.owner ||
          (_crossDeviceRole == CrossDeviceSessionRole.local &&
              _canUseCrossDevice)) &&
      sessionInProgress &&
      !isHandoffRequestedByMe;

  ActiveSessionConnectionState get crossDeviceConnectionState =>
      _activeSession?.realtime.connectionState ??
      ActiveSessionConnectionState.disconnected;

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

  /// Overtime as a mirroring device may show it. A follower has no clock of
  /// its own to trust: without a fresh owner heartbeat the only honest number
  /// is the countdown's floor, never the age of the row.
  bool get _mirrorOvertimeAllowed => overtimeApplies && !isRemoteLeaseStale;

  /// The planned length of the phase on screen, in whole minutes.
  /// The length the phase was planned for, which an extension does not change:
  /// `sessionTotalSec` grows when the user grants extra time (#166), but the
  /// row still says what the session was set up to be.
  int get plannedMinutes =>
      _plannedMinutesAtStart ?? (timer.sessionTotalSec / 60).round().clamp(1, 360);

  /// Captured when a focus session starts, cleared when it ends.
  int? _plannedMinutesAtStart;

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
    _notify();
    hooks.onChanged();
  }

  /// Called by the screen when the full-screen Flip Clock opens or closes,
  /// hiding the shell chrome on tablets and laptops and keeping the screen on.
  void setFlipClockFullScreen(bool active) {
    if (_flipClockFullScreen == active) return;
    _flipClockFullScreen = active;
    _syncKeepAwake();
    _notify();
    hooks.onChanged();
  }

  // ---------- Starting, pausing, resetting ----------

  /// Starts (or resumes) the countdown. Starting an already running session is
  /// a no-op: one ticker, one end time.
  void start() {
    if (_disposed || timer.running || isRemoteControlled) return;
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
      _plannedMinutesAtStart = (timer.sessionTotalSec / 60).round().clamp(1, 360);
      _sessionId ??= PomodoroService.newSessionId();
      _handoffCount = 0;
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
    if (_canUseCrossDevice) {
      unawaited(_publishOwnerStartOrUpdate(nowMs));
    }
    _notify();
    // The widget face is pushed from the app-level notify, and setCinemaMode
    // above short-circuits when cinema mode is already on - which is the
    // normal case for a second session. Without this the home widget never
    // learns that a session started (#168).
    hooks.onChanged();
  }

  /// Pauses a running session where the wall clock says it is.
  void pause() {
    if (!timer.running || isRemoteControlled) return;
    feedback.tap();
    feedback.pauseSound();
    final pausedAtMs = _clock().millisecondsSinceEpoch;
    _telemetry.pause(atMs: pausedAtMs);
    timer.pauseAt(pausedAtMs, overtime: overtimeApplies);
    _stopTicker();
    _leftAppAtMs = null;
    _backgroundedAtMs = null;
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(alarm.cancel());
    _syncKeepAwake();
    unawaited(_persist());
    _notifyFloatingTimer();
    if (_canUseCrossDevice && _crossDeviceRole == CrossDeviceSessionRole.owner) {
      unawaited(_publishOwnerUpdate(pausedAtMs));
    }
    _notify();
    // A pause is a face of its own on the widget (#168).
    hooks.onChanged();
  }

  void toggleStartPause() {
    if (isRemoteControlled) return;
    if (timer.running) {
      pause();
    } else {
      start();
    }
  }

  /// Drops the current phase back to its full length and stops. The session is
  /// not recorded: cancelling is not completing.
  void resetCurrentPhase() {
    if (isRemoteControlled) return;
    _awaitingDecision = false;
    // Everything the cancelled row needs, read before the phase is reset.
    final endedAtMs = _clock().millisecondsSinceEpoch;
    final startedAtMs = _sessionStartedAtMs;
    final sessionIdForRow = _sessionId;
    final handoffCountForRow = _handoffCount;
    final elapsedSec = _elapsedFocusSec(endedAtMs);
    final signals = _telemetry.freeze(endedAtMs: endedAtMs);
    final plannedForRow = plannedMinutes;
    final goalId = state.currentGoalId;
    final milestoneId = state.currentMilestoneId;
    final taskText = state.currentTask.trim();
    final segments = sessionSegments();
    final wasOwner = _crossDeviceRole == CrossDeviceSessionRole.owner;
    final sessionsTodayBefore = _sessionsTodayBefore;
    final focusMinutesTodayBefore = _focusMinutesTodayBefore;
    final utcOffsetMinAtStart = _utcOffsetMinAtStart;
    final platformAtStart = _platformAtStart;

    timer.stopAt();
    _stopTicker();
    _stopHeartbeatTimer();
    _cancelHandoffTimeoutTimer();
    resetSegments();
    _clearTelemetry();
    _sessionStartedAtMs = null;
    _sessionId = null;
    _handoffCount = 0;
    _plannedMinutesAtStart = null;
    _hardModeBroken = false;
    _leftAppAtMs = null;
    _backgroundedAtMs = null;
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(alarm.cancel());
    unawaited(_clearPersisted());
    setCinemaMode(false);
    timer.resetTo(phaseTotalSec());
    _syncKeepAwake();
    _notifyFloatingTimer();
    if (wasOwner) {
      unawaited(_tombstoneOwnedRemote(endedAtMs));
    }
    _notify();

    // A cancellation is recorded only once it is worth recording: a press that
    // was a mistake leaves nothing behind, and anything past a minute is a real
    // signal that the user stopped. It is not a session: no XP, no goal
    // credit, no counter, no streak (#92).
    if (startedAtMs != null && elapsedSec >= _minimumEndedSessionSec) {
      unawaited(
        recordPomodoroSession(
          sessionId: sessionIdForRow,
          handoffCount: handoffCountForRow,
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
          sessionsTodayBefore: sessionsTodayBefore,
          focusMinutesTodayBefore: focusMinutesTodayBefore,
          utcOffsetMin: utcOffsetMinAtStart,
          platform: platformAtStart,
        ),
      );
    }
  }

  /// Ends the active break phase early and returns to a ready Focus phase
  /// without recording any Pomodoro session or awarding XP.
  void skipBreak() {
    if (isRemoteControlled || timer.phase == PomodoroPhase.focus) return;
    final endedAtMs = _clock().millisecondsSinceEpoch;
    final wasOwner = _crossDeviceRole == CrossDeviceSessionRole.owner;
    timer.stopAt();
    _stopTicker();
    _stopHeartbeatTimer();
    _cancelHandoffTimeoutTimer();
    unawaited(alarm.cancel());
    unawaited(_clearPersisted());
    setCinemaMode(false);
    timer.advanceTo(
      PomodoroPhase.focus,
      PomodoroService.durationSeconds(
        PomodoroPhase.focus,
        focusMinutes: state.settings.focusMinutes,
        shortBreakMinutes: state.settings.shortBreakMinutes,
        longBreakMinutes: state.settings.longBreakMinutes,
      ),
    );
    _syncKeepAwake();
    _notifyFloatingTimer();
    if (wasOwner) {
      unawaited(_tombstoneOwnedRemote(endedAtMs));
    }
    _notify();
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
  ///
  /// Pass [notify] when called outside a widget build/didUpdateWidget pass so
  /// listeners update immediately.
  bool syncPhaseLengthFromSettings({bool notify = false}) {
    if (timer.running || timer.endTimeEpochMs != null) return false;
    if (timer.phase != PomodoroPhase.focus) return false;
    if (timer.remainingSec != timer.sessionTotalSec) return false;
    final target = phaseTotalSec();
    if (timer.sessionTotalSec == target && timer.remainingSec == target) {
      return false;
    }
    timer.resetTo(target);
    if (notify) _notify();
    return true;
  }

  /// One-tap start: a fresh focus Pomodoro, from the beginning, running.
  void startFocusSessionNow() {
    if (isRemoteControlled) return;
    resetSegments();
    _sessionStartedAtMs = null;
    _sessionId = null;
    _handoffCount = 0;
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
    _telemetry.begin(atMs: nowMs, platform: _platformName());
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
    if (_disposed || isRemoteControlled) return;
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
      // The planned time is up (#166). With overtime on the session does not
      // run on by itself any more: the clock stops at zero and the completion
      // screen asks what to do. Extra time is granted there, in whole minutes,
      // and only then does the clock move again.
      if (wasCountingDown) feedback.success();
      if (!_awaitingDecision) {
        timer.stopAt();
        timer.setRemaining(0);
        _awaitingDecision = true;
        _stopTicker();
        unawaited(HardModeService.stopForegroundTimer());
        _syncKeepAwake();
        unawaited(_persist());
        _notifyFloatingTimer();
        _notify();
      }
      return;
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

  /// Grants extra time on a finished focus phase (#166).
  ///
  /// The minutes are added to the same session's length and the clock counts
  /// them down; when they run out the completion screen comes back, so extra
  /// time is taken in blocks rather than as an open count-up. The session is
  /// still unrecorded at this point: it is recorded once, when the user leaves
  /// the completion screen.
  Future<void> extendFocus(int minutes) async {
    if (isRemoteControlled || !_awaitingDecision) return;
    final add = minutes.clamp(1, 60) * 60;
    _awaitingDecision = false;
    // The session keeps its planned length as the row's `planned_minutes`;
    // only the timer's total grows, which is what makes the elapsed minutes
    // (and therefore the XP) include the extension.
    timer.sessionTotalSec += add;
    timer.setRemaining(add);
    timer.startAt(_clock().millisecondsSinceEpoch);
    feedback.tap();
    _syncKeepAwake();
    _startForegroundTimer();
    _scheduleAlarm();
    _startTicker();
    await _persist();
    _notifyFloatingTimer();
    _notify();
  }

  /// Records the finished focus session and moves on (#166).
  ///
  /// [skipBreak] goes straight to the next focus round instead of the break,
  /// and marks the row as a skipped break so the analytics stay honest.
  Future<void> completeAwaiting({required bool skipBreak}) async {
    if (isRemoteControlled || !_awaitingDecision) return;
    _awaitingDecision = false;
    // The completion sheet is the surface for this finish, so the victory
    // cutscene is not raised on top of it.
    await _finishPhase(
      endedByUser: true,
      breakSkipped: skipBreak,
      silent: true,
    );
  }

  /// Ends the focus session on the user's word and records it exactly once.
  ///
  /// With overtime on nothing else can end a focus phase, so this is where the
  /// session's length becomes real: [PomodoroService.elapsedMinutes] counts the
  /// minutes actually spent (rounded up, and including the overtime) while
  /// `planned_minutes` keeps the length the phase was planned for. Ending a
  /// second time is a no-op: the first end already advanced the phase, so there
  /// is no session in progress left to record.
  Future<void> endSession() async {
    if (isRemoteControlled) return;
    if (_awaitingDecision) {
      await completeAwaiting(skipBreak: false);
      return;
    }
    if (!sessionInProgress) return;
    await _finishPhase(endedByUser: true);
  }

  Future<void> _finishPhase({
    required bool endedByUser,
    int? endedAtMsOverride,
    bool breakSkipped = false,
    bool silent = false,
  }) async {
    if (_disposed || _completing || isRemoteControlled) return;
    if (endedByUser && timer.phase != PomodoroPhase.focus) return;
    _completing = true;
    try {
      final finishMs = endedAtMsOverride ?? _clock().millisecondsSinceEpoch;
      if (endedByUser && timer.running && timer.endTimeEpochMs != null) {
        final liveRemaining = PomodoroService.computeLiveSeconds(
          endTimeEpochMs: timer.endTimeEpochMs!,
          nowEpochMs: finishMs,
          overtime: overtimeApplies,
        );
        if (timer.phase == PomodoroPhase.focus) {
          final deltaMin = timer.creditFocusMinutes(
            liveRemaining,
            allowOvertime: overtimeApplies,
          );
          if (deltaMin > 0) unawaited(addFocusStats(deltaMin, false));
        }
        timer.setRemaining(liveRemaining);
      }
      // Read the split before the timer rolls over to the next phase: advancing
      // resets the logged focus minutes it is measured against.
      final splitSegments = sessionSegments();
      final sessionIdForRow = _sessionId;
      final handoffCountForRow = _handoffCount;
      final wasOwner = _crossDeviceRole == CrossDeviceSessionRole.owner;
      resetSegments();
      timer.stopAt();
      _stopTicker();
      _stopHeartbeatTimer();
      _cancelHandoffTimeoutTimer();

      final finished = timer.phase;
      final effectiveHard = effectiveHardMode && !_hardModeBroken;
      _hardModeBroken = false;
      _leftAppAtMs = null;
      _backgroundedAtMs = null;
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
      _sessionId = null;
      _handoffCount = 0;
      final goalId = state.currentGoalId;
      final milestoneId = state.currentMilestoneId;
      final rawTask = state.currentTask.trim();
      final goalTitle = _goalTitle(goalId);
      final totalRounds = state.settings.pomodoroRounds;
      final completedRoundIndex = _focusDoneInCycle + 1;
      var next = PomodoroService.advance(
        finished: finished,
        focusDoneInCycle: _focusDoneInCycle,
        roundsPerCycle: totalRounds,
      );
      if (breakSkipped && next.phase != PomodoroPhase.focus) {
        // Skipping the break means the next thing armed is the focus round
        // that would have followed it, so the phase machine is stepped twice.
        next = PomodoroService.advance(
          finished: next.phase,
          focusDoneInCycle: next.focusDoneInCycle,
          roundsPerCycle: totalRounds,
        );
      }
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
      if (wasOwner) {
        unawaited(_tombstoneOwnedRemote(finishMs));
      }

      var xpEarned = 0;
      if (finished == PomodoroPhase.focus) {
        feedback.success();
        xpEarned = await recordPomodoroSession(
          sessionId: sessionIdForRow,
          handoffCount: handoffCountForRow,
          durationMinutes: completedMinutes,
          plannedMinutes: planned,
          startedAt: beganAt,
          goalId: goalId,
          milestoneId: milestoneId,
          taskText: rawTask.isNotEmpty ? rawTask : (goalTitle ?? ''),
          isManual: false,
          breakSkipped: breakSkipped,
          hardMode: effectiveHard,
          alreadyCountedMinutesInTodayStats: true,
          // What the session measured while it ran, closed at the instant it
          // ended so an open pause or absence cannot accrue past it (#92).
          signals: _telemetry.freeze(
            endedAtMs: finishMs,
          ),
          segments: splitSegments,
        );
        _clearTelemetry();
      } else {
        feedback.success();
        feedback.breakEnd();
      }

      _notify();
      if (!silent && !_completions.isClosed) {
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
    if (_canUseCrossDevice && _crossDeviceRole == CrossDeviceSessionRole.owner) {
      unawaited(_publishOwnerUpdate(_clock().millisecondsSinceEpoch));
    }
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
    final pausedAtMs = _clock().millisecondsSinceEpoch;
    if (timer.running) {
      _backgroundedAtMs ??= pausedAtMs;
      final endMs = timer.endTimeEpochMs;
      if (endMs != null && endMs <= _backgroundedAtMs!) {
        // Already in foreground overtime: stop the native service so the
        // lock-screen notification never keeps counting up in the background.
        unawaited(HardModeService.stopForegroundTimer());
      } else {
        // Passing overtime: false guarantees the Android foreground service and
        // lock-screen chronometer stop cleanly at zero while backgrounded (#154).
        _startForegroundTimer(overtime: false);
      }
    }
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
        await _persist();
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
    final backgroundedAtMs = _backgroundedAtMs;
    _backgroundedAtMs = null;
    final nowMs = _clock().millisecondsSinceEpoch;
    final endMs = timer.endTimeEpochMs;
    final endedWhileBackgrounded =
        timer.running &&
        endMs != null &&
        endMs <= nowMs &&
        backgroundedAtMs != null &&
        backgroundedAtMs < endMs;
    final frozenInBackgroundOvertime =
        timer.running &&
        endMs != null &&
        endMs <= nowMs &&
        backgroundedAtMs != null &&
        backgroundedAtMs >= endMs;

    _telemetry.awayEnd(atMs: endedWhileBackgrounded ? endMs : nowMs);
    _telemetry.unfocusedEnd(atMs: endedWhileBackgrounded ? endMs : nowMs);
    _rollCycleDate();
    final broke = _checkHardModeAway();
    final handled = await consumeForegroundTimerAction(
      backgroundedAtMs: backgroundedAtMs,
    );
    if (handled) return broke;

    if (endedWhileBackgrounded) {
      if (timer.phase == PomodoroPhase.focus) {
        final deltaMin = timer.creditFocusMinutes(0, allowOvertime: false);
        if (deltaMin > 0) unawaited(addFocusStats(deltaMin, false));
      }
      timer.setRemaining(0);
      await _finishPhase(endedByUser: false, endedAtMsOverride: endMs);
      return broke;
    }

    if (frozenInBackgroundOvertime) {
      if (!overtimeApplies) {
        timer.setRemaining(0);
        await _finishPhase(endedByUser: false, endedAtMsOverride: endMs);
        return broke;
      }
      final frozenRemaining = PomodoroService.computeLiveSeconds(
        endTimeEpochMs: endMs,
        nowEpochMs: backgroundedAtMs,
        overtime: true,
      );
      if (timer.phase == PomodoroPhase.focus) {
        final deltaMin = timer.creditFocusMinutes(
          frozenRemaining,
          allowOvertime: true,
        );
        if (deltaMin > 0) unawaited(addFocusStats(deltaMin, false));
      }
      // Re-anchor the deadline forward across the background gap so live
      // foreground count-up resumes cleanly from the frozen overtime value
      // without absorbing background time (#154).
      final reanchoredEndMs = nowMs - (backgroundedAtMs - endMs);
      timer.restore(
        phase: timer.phase,
        sessionTotalSec: timer.sessionTotalSec,
        remainingSec: frozenRemaining,
        loggedFocusMinutes: timer.loggedFocusMinutes,
        endTimeEpochMs: reanchoredEndMs,
      );
      unawaited(_persist());
      _notifyFloatingTimer();
      _notify();
      return broke;
    }

    _onTick();
    if (timer.running &&
        backgroundedAtMs != null &&
        timer.endTimeEpochMs != null &&
        timer.endTimeEpochMs! > nowMs &&
        overtimeApplies) {
      _startForegroundTimer();
    }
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

  /// Builds the single in-flight session snapshot shared by local persistence
  /// and `saaty_active_pomodoro.state`.
  Map<String, dynamic> _buildSnapshotMap({
    Map<String, dynamic>? telemetryOverride,
    int? handoffCountOverride,
  }) {
    final telemetryJson = telemetryOverride ?? _telemetry.toJson();
    return <String, dynamic>{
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
      'sessionId': _sessionId,
      'handoffCount': handoffCountOverride ?? _handoffCount,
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
      if (telemetryJson.isNotEmpty) 'telemetry': telemetryJson,
      'sessionsTodayBefore': _sessionsTodayBefore,
      'focusMinutesTodayBefore': _focusMinutesTodayBefore,
      'utcOffsetMinAtStart': _utcOffsetMinAtStart,
      'platformAtStart': _platformAtStart,
    };
  }

  /// Keeps the session across a restart, including the subtask split.
  Future<void> _persist() async {
    if (isRemoteControlled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final isPausedMidSession = timer.isPausedMidSession;
      if (!timer.running && timer.endTimeEpochMs == null && !isPausedMidSession) {
        await prefs.remove(_activePomoKey);
        return;
      }
      await prefs.setString(
        _activePomoKey,
        jsonEncode(_buildSnapshotMap()),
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
      final localSessionId = map['sessionId'] as String?;

      if (_disposed) return;

      // When cross-device sync is available, check the server BEFORE resuming
      // or closing an expired local snapshot. A device killed right after a
      // hand-off/takeover must never tick locally or write a colliding row.
      ActivePomodoroRecord? matchedOwnedRemote;
      if (_canUseCrossDevice && _activeSession != null) {
        try {
          _deviceId ??= await _activeSession.identity.getOrCreateDeviceId();
          if (_disposed) return;
          final remote = await _activeSession.store
              .fetchActive(settings: state.settings)
              .timeout(const Duration(seconds: 4));
          if (_disposed) return;
          if (remote != null) {
            if (remote.isDeleted &&
                localSessionId != null &&
                remote.sessionId == localSessionId) {
              await _clearPersisted();
              hooks.scheduleCloudSync();
              _notify();
              return;
            } else if (!remote.isDeleted && remote.ownerDevice != _deviceId) {
              if (localSessionId != null &&
                  remote.sessionId == localSessionId) {
                await _yieldToRemote(remote);
              } else {
                await _followRemote(remote);
              }
              return;
            } else if (!remote.isDeleted && remote.ownerDevice == _deviceId) {
              matchedOwnedRemote = remote;
            }
          }
        } catch (e, st) {
          logError('restorePersistedServerCheck', e, st);
        }
      }

      if (matchedOwnedRemote != null) {
        _remoteRecord = matchedOwnedRemote;
        _crossDeviceRole = CrossDeviceSessionRole.owner;
      }

      final resumed = wasRunning && savedEndMs != null;
      final nowMs = _clock().millisecondsSinceEpoch;
      if (wasRunning && savedEndMs != null && savedEndMs <= nowMs) {
        // A session whose planned end is already in the past must never resume
        // into runaway overtime or be closed as abandoned (#154). Record focus
        // sessions as completed at their planned length with zero overtime,
        // keeping the original start, session id, segments and telemetry,
        // clear the persisted snapshot, and tombstone any owned remote row.
        await _completeExpiredRestoredSession(
          restoredPhase: restoredPhase,
          startedAtMs: restoredStartMs ?? savedEndMs - restoredTotal * 1000,
          endedAtMs: savedEndMs,
          restoredCycle: restoredCycle,
          restoredLogged: restoredLogged,
          plannedMinutes: (restoredTotal / 60).round().clamp(1, 360),
          sessionId: localSessionId,
          handoffCount: (map['handoffCount'] as num?)?.toInt() ?? 0,
          hardMode: restoredHardMode,
          hardModeBroken: restoredHardBroken,
          goalId: map['goalId'] as String?,
          milestoneId: map['milestoneId'] as String?,
          taskText: (map['taskText'] as String?) ?? '',
          segments: restoredSegments,
          segmentStartLoggedMinutes: restoredSegmentStart,
          rawTelemetry: map['telemetry'],
          sessionsTodayBefore: (map['sessionsTodayBefore'] as num?)?.toInt(),
          focusMinutesTodayBefore:
              (map['focusMinutesTodayBefore'] as num?)?.toInt(),
          utcOffsetMinAtStart: (map['utcOffsetMinAtStart'] as num?)?.toInt(),
          platformAtStart: map['platformAtStart'] as String?,
        );
        if (matchedOwnedRemote != null) {
          await _tombstoneOwnedRemote(nowMs);
        }
        return;
      }
      _focusDoneInCycle = restoredCycle;
      _sessionStartedAtMs = restoredStartMs;
      _sessionId = localSessionId;
      _handoffCount = (map['handoffCount'] as num?)?.toInt() ?? 0;
      _sessionsTodayBefore = (map['sessionsTodayBefore'] as num?)?.toInt();
      _focusMinutesTodayBefore =
          (map['focusMinutesTodayBefore'] as num?)?.toInt();
      _utcOffsetMinAtStart = (map['utcOffsetMinAtStart'] as num?)?.toInt();
      _platformAtStart = map['platformAtStart'] as String?;
      final rawTelemetry = map['telemetry'];
      if (rawTelemetry is Map) {
        _telemetry.restoreFromJson(Map<String, dynamic>.from(rawTelemetry));
      }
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
        if (matchedOwnedRemote != null) _startHeartbeatTimer();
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

  /// Completes a persisted session whose planned end already passed while the
  /// app was closed, killed, or restored from backup (#154).
  ///
  /// Focus sessions are recorded as `completed` at their planned length with
  /// zero overtime, preserving their original start instant, session id,
  /// segments and in-flight telemetry (capped at [endedAtMs]). Breaks simply
  /// clear the snapshot and advance to focus.
  Future<void> _completeExpiredRestoredSession({
    required PomodoroPhase restoredPhase,
    required int startedAtMs,
    required int endedAtMs,
    required int restoredCycle,
    required int restoredLogged,
    required int plannedMinutes,
    required String? sessionId,
    required int handoffCount,
    required bool hardMode,
    required bool hardModeBroken,
    required String? goalId,
    required String? milestoneId,
    required String taskText,
    required List<PomodoroSegment> segments,
    required int segmentStartLoggedMinutes,
    required Object? rawTelemetry,
    required int? sessionsTodayBefore,
    required int? focusMinutesTodayBefore,
    required int? utcOffsetMinAtStart,
    required String? platformAtStart,
  }) async {
    await _clearPersisted();
    resetSegments();
    _sessionStartedAtMs = null;
    _sessionId = null;
    _handoffCount = 0;
    _plannedMinutesAtStart = null;
    _hardModeBroken = false;
    _leftAppAtMs = null;
    _backgroundedAtMs = null;
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(alarm.cancel());

    final next = PomodoroService.advance(
      finished: restoredPhase,
      focusDoneInCycle: restoredCycle,
      roundsPerCycle: state.settings.pomodoroRounds,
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
    setCinemaMode(false);
    _syncKeepAwake();
    _notifyFloatingTimer();

    if (restoredPhase != PomodoroPhase.focus) {
      _clearTelemetry();
      _notify();
      return;
    }

    final finalSegments = <PomodoroSegment>[...segments];
    final finalSegmentMinutes = plannedMinutes - segmentStartLoggedMinutes;
    if (finalSegments.isNotEmpty && finalSegmentMinutes > 0) {
      finalSegments.add(
        PomodoroSegment(
          goalId: goalId,
          milestoneId: milestoneId,
          minutes: finalSegmentMinutes,
        ),
      );
    }

    final prevSessionsBefore = _sessionsTodayBefore;
    final prevFocusBefore = _focusMinutesTodayBefore;
    final prevUtcOffset = _utcOffsetMinAtStart;
    final prevPlatform = _platformAtStart;
    _sessionsTodayBefore = sessionsTodayBefore;
    _focusMinutesTodayBefore = focusMinutesTodayBefore;
    _utcOffsetMinAtStart = utcOffsetMinAtStart;
    _platformAtStart = platformAtStart;

    SessionSignals? signals;
    if (rawTelemetry is Map && rawTelemetry.isNotEmpty) {
      final recorder = FocusTelemetryRecorder(clock: _clock);
      recorder.restoreFromJson(Map<String, dynamic>.from(rawTelemetry));
      signals = recorder.freeze(endedAtMs: endedAtMs);
    }

    final startedAt = DateTime.fromMillisecondsSinceEpoch(startedAtMs);
    final isToday = formatDateKey(startedAt) == formatDateKey(_clock());
    if (isToday) {
      final missingMinutes = (plannedMinutes - restoredLogged).clamp(
        0,
        plannedMinutes,
      );
      if (missingMinutes > 0) {
        state.focusMinutesToday += missingMinutes;
      }
    }

    final effectiveHard =
        dependencies.capabilities.effectiveHardMode(hardMode) &&
        !hardModeBroken;
    try {
      await recordPomodoroSession(
        sessionId: sessionId,
        handoffCount: handoffCount,
        durationMinutes: plannedMinutes,
        plannedMinutes: plannedMinutes,
        startedAt: startedAt,
        goalId: goalId,
        milestoneId: milestoneId,
        taskText: taskText.isNotEmpty ? taskText : (_goalTitle(goalId) ?? ''),
        isManual: false,
        hardMode: effectiveHard,
        endedReason: PomodoroSession.reasonCompleted,
        signals: signals,
        alreadyCountedMinutesInTodayStats: true,
        segments: finalSegments,
      );
    } finally {
      _sessionsTodayBefore = prevSessionsBefore;
      _focusMinutesTodayBefore = prevFocusBefore;
      _utcOffsetMinAtStart = prevUtcOffset;
      _platformAtStart = prevPlatform;
      _clearTelemetry();
    }
    _notify();
  }

  /// Applies a start/pause/cancel the notification's actions asked for while
  /// the app was away. Returns true when one was consumed.
  Future<bool> consumeForegroundTimerAction({int? backgroundedAtMs}) async {
    // A notification action from before the session reached zero would drag a
    // negative number back in. Once the completion screen is due, the only
    // things that move the session are the screen's own choices (#166).
    if (_awaitingDecision) return false;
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
        if (_canUseCrossDevice &&
            _crossDeviceRole == CrossDeviceSessionRole.owner) {
          unawaited(_publishOwnerUpdate(nowMs));
        }
        _notifyFloatingTimer();
        _notify();
        return true;
      }

      // During overtime the service's end time is already in the past, and
      // that is the anchor the count-up runs from, so a resume there is not
      // stale: it is the normal case (#112). Only a countdown whose end time
      // has gone by is ignored.
      if (action == 'resume' &&
          (newEndMs > nowMs ||
              (overtimeApplies &&
                  (backgroundedAtMs == null || backgroundedAtMs >= newEndMs)))) {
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
        if (_canUseCrossDevice &&
            _crossDeviceRole == CrossDeviceSessionRole.owner) {
          unawaited(_publishOwnerUpdate(nowMs));
        }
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
    unawaited(
      _keepAwake.sync(
        shouldKeepAwake:
            (!isRemoteControlled && timer.running) ||
            _aodActive ||
            _flipClockFullScreen,
      ),
    );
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
  void _startForegroundTimer({bool? overtime}) {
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
        // what lets it count up instead of freezing at 00:00 (#112). In the
        // background callers pass overtime: false so the lock-screen
        // chronometer always stops cleanly at zero (#154).
        overtime: overtime ?? overtimeApplies,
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
  int _crossDeviceConnectGen = 0;

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _crossDeviceConnectGen++;
    _stopTicker();
    _stopHeartbeatTimer();
    _cancelHandoffTimeoutTimer();
    _stopMirrorTimer();
    unawaited(_remoteUpdateSub?.cancel());
    unawaited(_remoteStateSub?.cancel());
    unawaited(_remoteReconnectSub?.cancel());
    unawaited(_activeSession?.dispose());
    unawaited(_keepAwake.release());
    unawaited(alarm.cancel());
    if (timer.running && !isRemoteControlled) {
      unawaited(HardModeService.stopForegroundTimer());
    }
    if (!_completions.isClosed) _completions.close();
    super.dispose();
  }

  // ---------- Cross-device live Pomodoro ----------

  /// Connects or disconnects the Realtime active-session channel whenever the
  /// signed-in account or Supabase/E2EE configuration changes.
  Future<void> syncCrossDeviceConnection() async {
    final service = _activeSession;
    if (service == null || _disposed) return;
    final gen = ++_crossDeviceConnectGen;
    if (!_canUseCrossDevice) {
      if (_crossDeviceConnected) {
        await _disconnectCrossDevice();
      }
      return;
    }
    final key =
        '${state.settings.supabaseUrl}|${state.settings.syncUserId}|'
        '${state.settings.e2eeEnabled}|${state.settings.e2eePassphrase.hashCode}';
    if (_crossDeviceConnected && _connectedUserKey == key) return;
    if (_crossDeviceConnected) {
      await _disconnectCrossDevice();
      if (_disposed || gen != _crossDeviceConnectGen) return;
    }
    _deviceId ??= await service.identity.getOrCreateDeviceId();
    if (_disposed || gen != _crossDeviceConnectGen) return;
    await _remoteUpdateSub?.cancel();
    await _remoteStateSub?.cancel();
    await _remoteReconnectSub?.cancel();
    if (_disposed || gen != _crossDeviceConnectGen) return;
    _connectedUserKey = key;
    _crossDeviceConnected = true;

    _remoteUpdateSub = service.realtime.updates.listen(
      (record) => unawaited(_handleRemoteRecord(record)),
    );
    _remoteStateSub = service.realtime.connectionStates.listen((_) => _notify());
    _remoteReconnectSub = service.realtime.reconnected.listen(
      (_) => unawaited(_reconcileFromServer()),
    );
    await service.realtime.connect(state.settings);
    if (_disposed || gen != _crossDeviceConnectGen) return;
    await _reconcileFromServer();
  }

  Future<void> _disconnectCrossDevice() async {
    _crossDeviceConnected = false;
    _connectedUserKey = null;
    _stopHeartbeatTimer();
    _cancelHandoffTimeoutTimer();
    _stopMirrorTimer();
    await _remoteUpdateSub?.cancel();
    _remoteUpdateSub = null;
    await _remoteStateSub?.cancel();
    _remoteStateSub = null;
    await _remoteReconnectSub?.cancel();
    _remoteReconnectSub = null;
    await _activeSession?.realtime.disconnect();
    _remoteRecord = null;
    if (isRemoteControlled) {
      _crossDeviceRole = CrossDeviceSessionRole.local;
      _sessionId = null;
      _handoffCount = 0;
      _sessionStartedAtMs = null;
      timer.resetTo(phaseTotalSec());
      _syncKeepAwake();
      _notifyFloatingTimer();
    } else if (_crossDeviceRole == CrossDeviceSessionRole.owner) {
      _crossDeviceRole = CrossDeviceSessionRole.local;
    }
    _notify();
  }

  void _startHeartbeatTimer() {
    if (_disposed || _heartbeatTimer != null) return;
    _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) {
      if (_disposed || _crossDeviceRole != CrossDeviceSessionRole.owner) {
        _stopHeartbeatTimer();
        return;
      }
      unawaited(_publishOwnerUpdate(_clock().millisecondsSinceEpoch));
    });
  }

  void _stopHeartbeatTimer() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _cancelHandoffTimeoutTimer() {
    _handoffTimeoutTimer?.cancel();
    _handoffTimeoutTimer = null;
  }

  void _startMirrorTimer() {
    if (_disposed || _mirrorTimer != null) return;
    _mirrorTimer = Timer.periodic(tickInterval, (_) => _onMirrorTick());
  }

  void _stopMirrorTimer() {
    _mirrorTimer?.cancel();
    _mirrorTimer = null;
  }

  /// Strictly read-only display update for followers and yielded devices.
  /// Never credits minutes, never completes phases, and never fires alarms.
  void _onMirrorTick() {
    if (_disposed || !isRemoteControlled) {
      _stopMirrorTimer();
      return;
    }
    final endMs = timer.endTimeEpochMs;
    if (!timer.running || endMs == null) return;
    final nowMs = _clock().millisecondsSinceEpoch;
    final nextRem = PomodoroService.computeLiveSeconds(
      endTimeEpochMs: endMs,
      nowEpochMs: nowMs,
      overtime: _mirrorOvertimeAllowed,
    );
    if (nextRem != timer.remainingSec) {
      timer.setRemaining(nextRem);
      state.floatingTimerRemainingSec.value = nextRem;
      _notify();
    }
  }

  Map<String, dynamic> _prepareTransferState(
    ActivePomodoroRecord source,
    int nowMs,
  ) {
    final nextState = Map<String, dynamic>.from(source.state);
    final prevHandoff = (nextState['handoffCount'] as num?)?.toInt() ?? 0;
    nextState['handoffCount'] = prevHandoff + 1;
    final wasRunning = nextState['running'] == true;
    final endMs = (nextState['endTimeEpochMs'] as num?)?.toInt();
    final phaseIdx = (nextState['phaseIndex'] as num?)?.toInt() ?? 0;
    final phaseVal =
        PomodoroPhase.values[phaseIdx.clamp(0, PomodoroPhase.values.length - 1)];
    final allowOvertime =
        state.settings.overtimeEnabled && phaseVal == PomodoroPhase.focus;
    if (wasRunning && endMs != null) {
      nextState['remainingSec'] = PomodoroService.computeLiveSeconds(
        endTimeEpochMs: endMs,
        nowEpochMs: nowMs,
        overtime: allowOvertime,
      );
    }
    final rawTelemetry = nextState['telemetry'];
    final temp = FocusTelemetryRecorder(clock: _clock);
    if (rawTelemetry is Map && rawTelemetry.isNotEmpty) {
      temp.restoreFromJson(Map<String, dynamic>.from(rawTelemetry));
    }
    temp.transferOut(atMs: nowMs);
    temp.recordPlatform(_platformName());
    final updatedTelemetry = temp.toJson();
    if (updatedTelemetry.isNotEmpty) {
      nextState['telemetry'] = updatedTelemetry;
    }
    return nextState;
  }

  Future<void> _publishOwnerStartOrUpdate(int nowMs) async {
    final service = _activeSession;
    if (service == null || !_canUseCrossDevice || _disposed) return;
    _deviceId ??= await service.identity.getOrCreateDeviceId();
    final currentRemote = _remoteRecord;
    if (_crossDeviceRole == CrossDeviceSessionRole.owner &&
        currentRemote != null &&
        !currentRemote.isDeleted &&
        currentRemote.sessionId == _sessionId) {
      await _publishOwnerUpdate(nowMs);
      return;
    }
    final sessionId = _sessionId ??= PomodoroService.newSessionId();
    try {
      final created = await service.store.startOrReplaceActive(
        settings: state.settings,
        sessionId: sessionId,
        ownerDevice: _deviceId!,
        ownerPlatform: _platformName() ?? 'windows',
        state: _buildSnapshotMap(),
        nowMs: nowMs,
      );
      if (_disposed) return;
      if (created != null) {
        _remoteRecord = created;
        _crossDeviceRole = CrossDeviceSessionRole.owner;
        _startHeartbeatTimer();
        _notify();
      } else {
        await _reconcileFromServer();
      }
    } catch (e, st) {
      // Offline start must never stop the local timer.
      logError('activeSessionStart', e, st);
    }
  }

  Future<bool> _publishOwnerUpdate(
    int nowMs, {
    String? handoffState,
    String? handoffByDevice,
    int? handoffAt,
    bool clearHandoff = false,
  }) async {
    final service = _activeSession;
    final current = _remoteRecord;
    if (service == null || !_canUseCrossDevice || _disposed) return false;
    if (current == null || _crossDeviceRole != CrossDeviceSessionRole.owner) {
      if (sessionInProgress || timer.running) {
        await _publishOwnerStartOrUpdate(nowMs);
        return _remoteRecord != null &&
            _crossDeviceRole == CrossDeviceSessionRole.owner;
      }
      return false;
    }
    _deviceId ??= await service.identity.getOrCreateDeviceId();
    try {
      final updated = await service.store.patchAsOwner(
        settings: state.settings,
        expectedRev: current.rev,
        ownerDevice: _deviceId!,
        state: _buildSnapshotMap(),
        nowMs: nowMs,
        handoffState: handoffState,
        handoffByDevice: handoffByDevice,
        handoffAt: handoffAt,
        clearHandoff: clearHandoff,
      );
      if (_disposed) return false;
      if (updated != null) {
        _remoteRecord = updated;
        _notify();
        return true;
      }
      // 0-row CAS loss: someone else claimed or tombstoned the lease.
      await _reconcileFromServer();
      return false;
    } catch (e, st) {
      // Network failure: stay owner locally and keep counting.
      logError('activeSessionHeartbeat', e, st);
      return false;
    }
  }

  /// Runs on app quit: a row this device owns must not outlive the app as a
  /// live session when the session is already over. A running session with
  /// time left keeps its row (the other device may still mirror it); a paused
  /// one in progress keeps it too. Anything else is tombstoned so no other
  /// device is left following a session nobody is holding.
  Future<void> tombstoneOwnedIfOver() async {
    if (_crossDeviceRole != CrossDeviceSessionRole.owner) return;
    final current = _remoteRecord;
    if (current == null || current.isDeleted) return;
    final nowMs = _clock().millisecondsSinceEpoch;
    final endMs = timer.endTimeEpochMs;
    final liveRunning = timer.running && endMs != null && nowMs < endMs;
    final pausedInProgress = !timer.running && sessionInProgress;
    if (liveRunning || pausedInProgress) return;
    await _tombstoneOwnedRemote(nowMs);
  }

  Future<void> _tombstoneOwnedRemote(int nowMs) async {
    final service = _activeSession;
    final current = _remoteRecord;
    final deviceId = _deviceId;
    _remoteRecord = null;
    if (_crossDeviceRole == CrossDeviceSessionRole.owner) {
      _crossDeviceRole = CrossDeviceSessionRole.local;
    }
    if (service == null ||
        current == null ||
        deviceId == null ||
        current.isDeleted) {
      return;
    }
    try {
      await service.store.tombstoneActive(
        settings: state.settings,
        expectedRev: current.rev,
        ownerDevice: deviceId,
        nowMs: nowMs,
      );
    } catch (e, st) {
      logError('activeSessionTombstone', e, st);
    }
  }

  /// Reconciles local ownership against the live server row.
  Future<void> _reconcileFromServer() async {
    final service = _activeSession;
    if (service == null || !_canUseCrossDevice || _disposed) return;
    _deviceId ??= await service.identity.getOrCreateDeviceId();
    try {
      final remote = await service.store.fetchActive(settings: state.settings);
      if (_disposed) return;
      await _handleRemoteRecord(remote);
    } catch (e, st) {
      logError('activeSessionReconcile', e, st);
    }
  }

  Future<void> _handleRemoteRecord(ActivePomodoroRecord? remote) async {
    if (_disposed) return;
    final deviceId = _deviceId;
    if (remote == null || remote.isDeleted) {
      final endedSameSession =
          remote != null &&
          remote.isDeleted &&
          _sessionId != null &&
          remote.sessionId == _sessionId;
      if (_crossDeviceRole == CrossDeviceSessionRole.owner && endedSameSession) {
        // Another device took over after a partition and already finished this
        // session. Stop locally and NEVER write a colliding history row.
        await _stopForRemoteTakeoverEnd();
        hooks.scheduleCloudSync();
      } else if (isRemoteControlled) {
        _stopMirrorTimer();
        _remoteRecord = null;
        _crossDeviceRole = CrossDeviceSessionRole.local;
        _sessionId = null;
        _handoffCount = 0;
        _sessionStartedAtMs = null;
        timer.resetTo(phaseTotalSec());
        _syncKeepAwake();
        _notifyFloatingTimer();
        hooks.scheduleCloudSync();
        _notify();
      } else if (_crossDeviceRole == CrossDeviceSessionRole.owner &&
          remote == null &&
          (timer.running || sessionInProgress)) {
        // Row was deleted server-side (e.g. account reset); keep local timer
        // unlinked rather than crashing.
        _remoteRecord = null;
        _stopHeartbeatTimer();
        _cancelHandoffTimeoutTimer();
        _crossDeviceRole = CrossDeviceSessionRole.local;
        _notify();
      } else if (_crossDeviceRole == CrossDeviceSessionRole.local &&
          (timer.running || sessionInProgress) &&
          remote == null) {
        // Started offline and now online with no server row: publish it.
        unawaited(_publishOwnerStartOrUpdate(_clock().millisecondsSinceEpoch));
      }
      return;
    }

    // Ignore stale pushes behind a rev we already observed.
    final prev = _remoteRecord;
    if (prev != null &&
        prev.sessionId == remote.sessionId &&
        remote.rev < prev.rev) {
      return;
    }

    if (deviceId != null && remote.ownerDevice == deviceId) {
      _remoteRecord = remote;
      _crossDeviceRole = CrossDeviceSessionRole.owner;
      if (!remote.isHandoffRequested) _cancelHandoffTimeoutTimer();
      _startHeartbeatTimer();
      _notify();
      return;
    }

    // A row left behind by a device that went away mid-session: stale lease,
    // end long past. Mirroring it would show the row's age as overtime and
    // offer a take-over that adopts the same runaway clock, so let it go.
    if (deviceId != null &&
        remote.ownerDevice != deviceId &&
        _isDeadRemoteRow(remote, _clock().millisecondsSinceEpoch)) {
      await _dropDeadRemote(remote);
      return;
    }

    // Owned by another device.
    final shouldYield =
        _crossDeviceRole == CrossDeviceSessionRole.owner ||
        (_sessionId != null && _sessionId == remote.sessionId && isTicking);
    if (shouldYield) {
      await _yieldToRemote(remote);
    } else {
      await _followRemote(remote);
    }
  }

  Future<void> _stopForRemoteTakeoverEnd() async {
    _stopTicker();
    _stopHeartbeatTimer();
    _cancelHandoffTimeoutTimer();
    _stopMirrorTimer();
    resetSegments();
    _clearTelemetry();
    _sessionStartedAtMs = null;
    _sessionId = null;
    _handoffCount = 0;
    _plannedMinutesAtStart = null;
    _hardModeBroken = false;
    _leftAppAtMs = null;
    _backgroundedAtMs = null;
    _remoteRecord = null;
    _crossDeviceRole = CrossDeviceSessionRole.local;
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(alarm.cancel());
    setCinemaMode(false);
    timer.resetTo(phaseTotalSec());
    _syncKeepAwake();
    _notifyFloatingTimer();
    _notify();
    await _clearPersisted();
  }

  void _applyMirrorSnapshot(ActivePomodoroRecord record) {
    final map = record.state;
    final phaseIdx = (map['phaseIndex'] as num?)?.toInt() ?? 0;
    final mirroredPhase =
        PomodoroPhase.values[phaseIdx.clamp(0, PomodoroPhase.values.length - 1)];
    final totalSec = (map['sessionTotalSec'] as num?)?.toInt() ?? phaseTotalSec();
    final isRunning = map['running'] == true;
    final endMs = (map['endTimeEpochMs'] as num?)?.toInt();
    final savedRem = (map['remainingSec'] as num?)?.toInt() ?? totalSec;
    final nowMs = _clock().millisecondsSinceEpoch;
    final computedRem = isRunning && endMs != null
        ? PomodoroService.computeLiveSeconds(
            endTimeEpochMs: endMs,
            nowEpochMs: nowMs,
            // Overtime needs a live owner. Without a heartbeat the gap past
            // the end is the row's age, not time spent focusing.
            overtime: state.settings.overtimeEnabled &&
                mirroredPhase == PomodoroPhase.focus &&
                !record.isLeaseStale(nowMs),
          )
        : savedRem;
    _sessionId = record.sessionId;
    _handoffCount = (map['handoffCount'] as num?)?.toInt() ?? 0;
    _sessionStartedAtMs = (map['sessionStartedAtMs'] as num?)?.toInt();
    _focusDoneInCycle = (map['focusDoneInCycle'] as num?)?.toInt() ?? 0;
    state.currentGoalId = map['goalId'] as String?;
    state.currentMilestoneId = map['milestoneId'] as String?;
    if (!record.needsPassphrase) {
      state.currentTask = (map['taskText'] as String?) ?? '';
    }
    timer.restore(
      phase: mirroredPhase,
      sessionTotalSec: totalSec,
      remainingSec: computedRem,
      loggedFocusMinutes: (map['loggedFocusMinutes'] as num?)?.toInt() ?? 0,
      endTimeEpochMs: isRunning ? endMs : null,
    );
  }

  Future<void> _yieldToRemote(ActivePomodoroRecord record) async {
    _stopTicker();
    _stopHeartbeatTimer();
    _cancelHandoffTimeoutTimer();
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(alarm.cancel());
    _clearTelemetry();
    _hardModeBroken = false;
    _leftAppAtMs = null;
    _backgroundedAtMs = null;
    _remoteRecord = record;
    _crossDeviceRole = CrossDeviceSessionRole.yielded;
    _applyMirrorSnapshot(record);
    if (timer.running) {
      _startMirrorTimer();
    } else {
      _stopMirrorTimer();
    }
    _syncKeepAwake();
    _notifyFloatingTimer();
    _notify();
    await _clearPersisted();
  }

  /// Lets go of a remote session that is already over on a device that went
  /// away, and remembers which device it was so the user is told once.
  Future<void> _dropDeadRemote(ActivePomodoroRecord record) async {
    if (!isRemoteControlled || _sessionId != record.sessionId) return;
    _stopMirrorTimer();
    _remoteRecord = null;
    _crossDeviceRole = CrossDeviceSessionRole.local;
    _remoteEndedPlatform = record.ownerPlatform;
    _sessionId = null;
    _handoffCount = 0;
    _sessionStartedAtMs = null;
    timer.resetTo(phaseTotalSec());
    _syncKeepAwake();
    _notifyFloatingTimer();
    hooks.scheduleCloudSync();
    await _clearPersisted();
    _notify();
  }

  Future<void> _followRemote(ActivePomodoroRecord record) async {
    _remoteEndedPlatform = null;
    final stayYielded =
        _crossDeviceRole == CrossDeviceSessionRole.yielded &&
        _remoteRecord?.sessionId == record.sessionId;
    final hadTicker = _ticker != null;
    if (hadTicker) {
      _stopTicker();
      _stopHeartbeatTimer();
      _cancelHandoffTimeoutTimer();
      unawaited(alarm.cancel());
      unawaited(HardModeService.stopForegroundTimer());
      unawaited(HardModeService.stopScreenPinning());
    }
    _remoteRecord = record;
    _crossDeviceRole = stayYielded
        ? CrossDeviceSessionRole.yielded
        : CrossDeviceSessionRole.follower;
    _applyMirrorSnapshot(record);
    if (timer.running) {
      _startMirrorTimer();
    } else {
      _stopMirrorTimer();
    }
    _syncKeepAwake();
    _notifyFloatingTimer();
    _notify();
    if (hadTicker) {
      await _clearPersisted();
    }
  }

  void _adoptOwnedRecord(ActivePomodoroRecord record, int nowMs) {
    _remoteEndedPlatform = null;
    _stopMirrorTimer();
    _cancelHandoffTimeoutTimer();
    final map = record.state;
    final phaseIdx = (map['phaseIndex'] as num?)?.toInt() ?? 0;
    final restoredPhase =
        PomodoroPhase.values[phaseIdx.clamp(0, PomodoroPhase.values.length - 1)];
    final totalSec = (map['sessionTotalSec'] as num?)?.toInt() ?? phaseTotalSec();
    final isRunning = map['running'] == true;
    final endMs = (map['endTimeEpochMs'] as num?)?.toInt();
    final savedRem = (map['remainingSec'] as num?)?.toInt() ?? totalSec;
    final allowOvertime =
        state.settings.overtimeEnabled && restoredPhase == PomodoroPhase.focus;
    final computedRem = isRunning && endMs != null
        ? PomodoroService.computeLiveSeconds(
            endTimeEpochMs: endMs,
            nowEpochMs: nowMs,
            overtime: allowOvertime,
          )
        : savedRem;

    _remoteRecord = record;
    _crossDeviceRole = CrossDeviceSessionRole.owner;
    _sessionId = record.sessionId;
    _handoffCount = (map['handoffCount'] as num?)?.toInt() ?? 0;
    _sessionStartedAtMs = (map['sessionStartedAtMs'] as num?)?.toInt();
    _focusDoneInCycle = (map['focusDoneInCycle'] as num?)?.toInt() ?? 0;
    _cycleDateKey = (map['cycleDate'] as String?) ?? formatDateKey(_clock());
    _hardMode = dependencies.capabilities.effectiveHardMode(
      map['hardMode'] == true,
    );
    _hardModeBroken = false;
    _leftAppAtMs = null;
    _closedSegments
      ..clear()
      ..addAll(decodePomodoroSegments(map['segments']));
    final restoredLogged = (map['loggedFocusMinutes'] as num?)?.toInt() ?? 0;
    _segmentStartLoggedMinutes =
        ((map['segmentStartLoggedMinutes'] as num?)?.toInt() ?? 0).clamp(
          0,
          restoredLogged,
        );
    _sessionsTodayBefore = (map['sessionsTodayBefore'] as num?)?.toInt();
    _focusMinutesTodayBefore =
        (map['focusMinutesTodayBefore'] as num?)?.toInt();
    _utcOffsetMinAtStart = (map['utcOffsetMinAtStart'] as num?)?.toInt();
    _platformAtStart = map['platformAtStart'] as String?;

    final rawTelemetry = map['telemetry'];
    if (rawTelemetry is Map && rawTelemetry.isNotEmpty) {
      _telemetry.restoreFromJson(Map<String, dynamic>.from(rawTelemetry));
    } else {
      _telemetry.begin(
        atMs: _sessionStartedAtMs ?? nowMs,
        platform: _platformName(),
      );
    }
    _telemetry.transferOut(atMs: nowMs);
    _telemetry.recordPlatform(_platformName());

    state.currentGoalId = map['goalId'] as String?;
    state.currentMilestoneId = map['milestoneId'] as String?;
    if (!record.needsPassphrase) {
      state.currentTask = (map['taskText'] as String?) ?? '';
    }

    timer.restore(
      phase: restoredPhase,
      sessionTotalSec: totalSec,
      remainingSec: computedRem,
      loggedFocusMinutes: restoredLogged,
      endTimeEpochMs: isRunning ? endMs : null,
    );

    if (isRunning) {
      setCinemaMode(true);
      _startForegroundTimer();
      _scheduleAlarm();
      _startTicker();
    }
    _syncKeepAwake();
    _startHeartbeatTimer();
    _notifyFloatingTimer();
    unawaited(_persist());
    _notify();
  }

  /// Marks the active session as awaiting another device to claim it.
  /// This device keeps running locally until another device actually claims the
  /// lease or [handoffTimeout] elapses.
  Future<bool> requestHandoff() async {
    if (!canRequestHandoff || _activeSession == null) return false;
    final nowMs = _clock().millisecondsSinceEpoch;
    _deviceId ??= await _activeSession.identity.getOrCreateDeviceId();
    if (_remoteRecord == null ||
        _crossDeviceRole != CrossDeviceSessionRole.owner) {
      await _publishOwnerStartOrUpdate(nowMs);
      if (_remoteRecord == null ||
          _crossDeviceRole != CrossDeviceSessionRole.owner) {
        return false;
      }
    }
    final ok = await _publishOwnerUpdate(
      nowMs,
      handoffState: 'requested',
      handoffByDevice: _deviceId,
      handoffAt: nowMs,
    );
    if (!ok) return false;
    _cancelHandoffTimeoutTimer();
    _handoffTimeoutTimer = Timer(
      handoffTimeout,
      () => unawaited(_onHandoffTimeout()),
    );
    return true;
  }

  Future<void> _onHandoffTimeout() async {
    _handoffTimeoutTimer = null;
    if (_disposed ||
        _crossDeviceRole != CrossDeviceSessionRole.owner ||
        !(_remoteRecord?.isHandoffRequested ?? false)) {
      return;
    }
    await _publishOwnerUpdate(
      _clock().millisecondsSinceEpoch,
      clearHandoff: true,
    );
    hooks.showSnack('لم يستلم أي جهاز آخر الجلسة — مستمر هنا');
  }

  Future<void> cancelHandoffRequest() async {
    _cancelHandoffTimeoutTimer();
    if (_crossDeviceRole != CrossDeviceSessionRole.owner) return;
    await _publishOwnerUpdate(
      _clock().millisecondsSinceEpoch,
      clearHandoff: true,
    );
  }

  /// Claims a session whose owner requested a hand-off to another device.
  Future<bool> acceptHandoff() async {
    final service = _activeSession;
    final current = _remoteRecord;
    if (service == null || current == null || !current.isHandoffRequested) {
      return false;
    }
    // Same rule as a stale-lease take-over: never adopt a session whose end
    // is long past, or the gap since then is credited as focus here.
    if (_endedLongAgo(current, _clock().millisecondsSinceEpoch)) return false;
    try {
      final nowMs = _clock().millisecondsSinceEpoch;
      _deviceId ??= await service.identity.getOrCreateDeviceId();
      if (_disposed) return false;
      final nextState = _prepareTransferState(current, nowMs);
      final won = await service.store.claimHandoff(
        settings: state.settings,
        expectedRev: current.rev,
        newOwnerDevice: _deviceId!,
        newOwnerPlatform: _platformName() ?? 'windows',
        state: nextState,
        nowMs: nowMs,
      );
      if (_disposed) return false;
      if (won == null) {
        await _reconcileFromServer();
        return false;
      }
      _adoptOwnedRecord(won, nowMs);
      return true;
    } catch (e, st) {
      logError('acceptHandoff', e, st);
      return false;
    }
  }

  /// Claims a session whose owner heartbeat has gone stale (>= 90s).
  Future<bool> takeOverStaleLease() async {
    final service = _activeSession;
    final current = _remoteRecord;
    if (service == null || current == null || !isRemoteLeaseStale) {
      return false;
    }
    // A session that ended long ago is not taken over: adopting it would
    // credit the gap since its end as focus time on this device.
    if (_endedLongAgo(current, _clock().millisecondsSinceEpoch)) return false;
    try {
      final nowMs = _clock().millisecondsSinceEpoch;
      _deviceId ??= await service.identity.getOrCreateDeviceId();
      if (_disposed) return false;
      final nextState = _prepareTransferState(current, nowMs);
      final won = await service.store.claimStaleLease(
        settings: state.settings,
        expectedRev: current.rev,
        staleCutoffMs: nowMs - ActivePomodoroRecord.staleLeaseMs,
        newOwnerDevice: _deviceId!,
        newOwnerPlatform: _platformName() ?? 'windows',
        state: nextState,
        nowMs: nowMs,
      );
      if (_disposed) return false;
      if (won == null) {
        await _reconcileFromServer();
        return false;
      }
      _adoptOwnedRecord(won, nowMs);
      return true;
    } catch (e, st) {
      logError('takeOverStaleLease', e, st);
      return false;
    }
  }

  /// Pulls ownership back to this device. UI callers must gate this behind an
  /// explicit confirmation dialog so it cannot happen by accident.
  Future<bool> takeBackYieldedSession() async {
    final service = _activeSession;
    final current = _remoteRecord;
    if (service == null ||
        current == null ||
        current.isDeleted ||
        !isRemoteControlled) {
      return false;
    }
    try {
      final nowMs = _clock().millisecondsSinceEpoch;
      _deviceId ??= await service.identity.getOrCreateDeviceId();
      if (_disposed) return false;
      final nextState = _prepareTransferState(current, nowMs);
      final won = await service.store.forceTakeover(
        settings: state.settings,
        expectedRev: current.rev,
        newOwnerDevice: _deviceId!,
        newOwnerPlatform: _platformName() ?? 'windows',
        state: nextState,
        nowMs: nowMs,
      );
      if (_disposed) return false;
      if (won == null) {
        await _reconcileFromServer();
        return false;
      }
      _adoptOwnedRecord(won, nowMs);
      return true;
    } catch (e, st) {
      logError('takeBackYieldedSession', e, st);
      return false;
    }
  }
  void setCinemaMode(bool active) {
    if (state.cinemaMode == active && (active || !_flipClockFullScreen)) return;
    state.cinemaMode = active;
    if (active) {
      state.timerMinimized = false;
    } else if (_flipClockFullScreen) {
      _flipClockFullScreen = false;
      _syncKeepAwake();
    }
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
    if (prevRunning != running) {
      unawaited(_syncFocusQuiet());
    }
    if (structuralChange || prevMinimized != state.timerMinimized) {
      hooks.onChanged();
    }
  }

  /// Keeps Saaty's own reminders quiet for exactly as long as a focus phase is
  /// running (#167).
  ///
  /// A running focus phase mutes every reminder kind the scheduler produces, on
  /// this device and, because the follower applies the owner's state to its own
  /// timer, on the other device too. The moment the phase stops, is paused, or
  /// finishes, the mute is lifted: nothing stays silent once the work is over.
  /// The session's own cues are separate notification ids and are never muted.
  Future<void> _syncFocusQuiet() async {
    // A follower counts too: the phone must stay quiet for a session the laptop
    // owns, which is the whole point of the cross-device half of #167.
    final quiet = timer.running && timer.phase == PomodoroPhase.focus;
    final until = quiet
        ? _clock().add(
            Duration(seconds: timer.remainingSec.clamp(0, 24 * 3600) + 60),
          )
        : _clock();
    await suppressHourlyUntil(until);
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

  /// Test hook: puts the round counter where a test needs it (#171).
  @visibleForTesting
  void debugSetFocusDoneInCycle(int value) => _focusDoneInCycle = value;

  /// Starts a fresh set at round 1 without touching the running session (#171).
  ///
  /// The counter is the only thing that moves: a session in progress keeps its
  /// own timer, the rows already recorded keep their round, and the next break
  /// after the reset is the short one because the phase machine is untouched.
  Future<void> startNewSet() async {
    if (isRemoteControlled) return;
    if (_focusDoneInCycle == 0) return;
    _focusDoneInCycle = 0;
    await _persist();
    _notify();
  }

  void minimizeTimer() {
    if (!state.activeTimerRunning) return;
    state.timerMinimized = true;
    state.cinemaMode = false;
    if (_flipClockFullScreen) {
      _flipClockFullScreen = false;
      _syncKeepAwake();
    }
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
    String? sessionId,
    int? handoffCount,
    int? plannedMinutes,
    DateTime? startedAt,
    String? goalId,
    String? milestoneId,
    String taskText = '',
    String? dateKey,
    bool isManual = false,
    bool hardMode = false,
    String? endedReason,
    bool breakSkipped = false,
    SessionSignals? signals,
    bool alreadyCountedMinutesInTodayStats = false,
    List<PomodoroSegment> segments = const [],
    int? sessionsTodayBefore,
    int? focusMinutesTodayBefore,
    int? utcOffsetMin,
    String? platform,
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

    final hasAndroidTelemetry =
        (signals?.measuredAway ?? false) || dependencies.capabilities.isAndroid;
    final hasDesktopTelemetry =
        (signals?.measuredUnfocused ?? false) ||
        dependencies.capabilities.isDesktop;

    final session = PomodoroSession(
      id: sessionId ?? PomodoroService.newSessionId(),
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
      // Preserve Android's away measurements even if a Windows device finishes
      // the session after a hand-off, and vice versa for desktop unfocused.
      awayCount:
          signals == null || !hasAndroidTelemetry ? null : signals.awayCount,
      awaySec: signals == null || !hasAndroidTelemetry ? null : signals.awaySec,
      endedReason: reason,
      // Null when no skip decision was made, so a row that never had one does
      // not claim a false skip.
      breakSkipped: breakSkipped ? true : null,
      localHour: beganAt.hour,
      dayOfWeek: beganAt.weekday,
      telemetrySource: isManual
          ? PomodoroSession.sourceManual
          : PomodoroSession.sourceLive,
      longestFocusSec: signals?.longestFocusSec,
      timeToFirstPauseSec: signals?.timeToFirstPauseSec,
      sessionsTodayBefore:
          isManual ? null : (sessionsTodayBefore ?? _sessionsTodayBefore),
      focusMinutesTodayBefore: isManual
          ? null
          : (focusMinutesTodayBefore ?? _focusMinutesTodayBefore),
      utcOffsetMin:
          utcOffsetMin ?? _utcOffsetMinAtStart ?? beganAt.timeZoneOffset.inMinutes,
      telemetryVersion: PomodoroSession.telemetryVersionCurrent,
      unfocusedSec:
          signals == null || !hasDesktopTelemetry ? null : signals.unfocusedSec,
      platform: platform ?? _platformAtStart ?? _platformName(),
      handoffCount: isManual ? null : handoffCount,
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
    await _applyGoalMinuteAttribution(
      attribution,
      sign: 1,
      lastWorkedDate: sessionDate,
    );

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

  /// Applies or reverses goal & milestone minute attributions from a session.
  Future<void> _applyGoalMinuteAttribution(
    ({Map<String, int> byGoal, Map<String, int> byMilestone}) attribution, {
    required int sign,
    String? lastWorkedDate,
  }) async {
    for (final entry in attribution.byGoal.entries) {
      final idx = state.goals.indexWhere((g) => g.id == entry.key);
      if (idx < 0) continue;
      final g = state.goals[idx];
      final newMin =
          (g.totalLoggedMinutes + sign * entry.value).clamp(0, 6000000);
      final updatedMilestones = g.milestones
          .map(
            (m) => attribution.byMilestone.containsKey(m.id)
                ? m.copyWith(
                    spentMinutes:
                        (m.spentMinutes + sign * attribution.byMilestone[m.id]!)
                            .clamp(0, 6000000),
                  )
                : m,
          )
          .toList();
      await dependencies.data.upsertGoal(
        g.copyWith(
          loggedMinutes: newMin,
          loggedHours: newMin ~/ 60,
          lastWorkedDate: lastWorkedDate ?? g.lastWorkedDate,
          milestones: updatedMilestones,
        ),
      );
    }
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
      hooks.scheduleCloudSync();
      unawaited(hooks.refreshWidgets());
      unawaited(hooks.syncStreakRiskReminder());
      unawaited(hooks.syncGoalDeadlineReminders());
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
    await _applyGoalMinuteAttribution(attribution, sign: -1);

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
    hooks.scheduleCloudSync();
    unawaited(hooks.refreshWidgets());
    unawaited(hooks.syncStreakRiskReminder());
    unawaited(hooks.syncGoalDeadlineReminders());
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
      'تم تعديل البومودورو تلقائياً: $focusMin د تركيز / $breakMin د راحة ✓',
    );
  }
}
