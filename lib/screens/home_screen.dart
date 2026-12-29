import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_models.dart';
import '../services/streak_service.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import '../widgets/desktop/desktop_grid.dart';
import '../widgets/desktop/desktop_home_grid.dart';
import '../widgets/desktop/desktop_home_widgets.dart';
import '../widgets/desktop/desktop_timer_card.dart';
import '../state/coordinators/timer_session_controller.dart';
import '../state/pomodoro_timer.dart';
import '../platform/platform.dart';
import '../services/flip_focus_service.dart';
import '../services/hard_mode_service.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import '../services/pomodoro_service.dart';
import '../services/update_check_service.dart';
import '../widgets/clock_pill.dart';
import '../widgets/cross_device_session_banner.dart';
import '../widgets/saaty_flip_clock.dart';
import '../widgets/saaty_horizon_backdrop.dart';
import 'home/focus_session_chrome.dart';
import 'home/home_cinema_view.dart';
import 'home/session_end_action.dart';
import 'home/home_countdown_card.dart';
import 'home/home_current_period_card.dart';
import 'home/home_period_slots_list.dart';
import 'home/goal_milestone_picker_modal.dart';
import 'home/home_summary_banner.dart';
import 'home/manual_pomodoro_modal.dart';
import 'home/home_oled_aod_view.dart';
import '../widgets/saaty_cutscene_overlay.dart';
import '../widgets/new_set_sheet.dart';
import '../widgets/session_completion_sheet.dart';

/// Opens a trusted update link in the system browser. On Windows the installer
/// asset downloads there, which is also where SmartScreen asks for confirmation.
Future<void> _openUpdateUrl(String url) async {
  if (!UpdateCheckService.isTrustedUpdateUrl(url)) return;
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Home, and the only screen that draws the focus session.
///
/// It does not run the session: [controller] owns the countdown, the phase
/// completion and the recording. This screen reads that state, asks the
/// controller to start/pause/reset, and shows what happened when a phase ends.
class HomeScreen extends StatefulWidget {
  /// The live focus session owned by the app controller.
  final TimerSessionController controller;
  final AppSettings settings;
  final List<JournalEntry> entries;
  final List<Goal> goals;

  /// The dates the user is counting down to (#101).
  final List<Countdown> countdowns;

  /// Stores a countdown; null when the screen cannot write one.
  final CountdownSaver? onSaveCountdown;

  /// Tombstones a countdown.
  final Future<void> Function(String id)? onDeleteCountdown;

  final List<CalendarEventItem> todayCalendarEvents;
  final String currentTask;
  final String? currentGoalId;
  final String? currentMilestoneId;
  final int focusMinutesToday;
  final int pomodorosToday;
  final int currentStreak;
  final bool cinemaMode;
  final ValueChanged<String> onTaskChanged;
  final ValueChanged<String?> onGoalChanged;
  final ValueChanged<String?>? onMilestoneChanged;
  final void Function(String goalId, String milestoneId, bool done)?
  onToggleMilestone;
  final ValueChanged<bool>? onFlipToFocusChanged;
  final void Function({
    int? hour,
    String? dateKey,
    String? prefillText,
    String? prefillGoalId,
  })
  onOpenCheckin;
  final int autoStartPomodoroSignal;

  /// A start/pause asked for from Mini Mode or the tray (#33). The screen is
  /// still the one that starts, pauses and completes the session until #71.
  final int pomodoroControlSignal;
  final PomodoroControlCommand pomodoroControlCommand;
  final UpdateInfo? availableUpdate;
  final VoidCallback? onDismissUpdate;

  const HomeScreen({
    super.key,
    required this.controller,
    required this.settings,
    required this.entries,
    required this.goals,
    this.countdowns = const [],
    this.onSaveCountdown,
    this.onDeleteCountdown,
    required this.todayCalendarEvents,
    required this.currentTask,
    required this.currentGoalId,
    this.currentMilestoneId,
    required this.focusMinutesToday,
    required this.pomodorosToday,
    this.currentStreak = 0,
    this.cinemaMode = false,
    required this.onTaskChanged,
    required this.onGoalChanged,
    this.onMilestoneChanged,
    this.onToggleMilestone,
    this.onFlipToFocusChanged,
    required this.onOpenCheckin,
    this.autoStartPomodoroSignal = 0,
    this.pomodoroControlSignal = 0,
    this.pomodoroControlCommand = PomodoroControlCommand.none,
    this.availableUpdate,
    this.onDismissUpdate,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  TimerSessionController get _session => widget.controller;

  // The session's numbers, read straight off the controller.
  PomodoroPhase get _phase => _session.phase;
  int get _remainingSec => _session.remainingSec;
  int get _sessionTotalSec => _session.sessionTotalSec;
  int get _loggedFocusMinutes => _session.loggedFocusMinutes;
  bool get _running => _session.running;
  bool get _effectiveHardMode => _session.effectiveHardMode;
  bool get _sessionInProgress => _session.sessionInProgress;
  bool get _oledAodMode => _session.aodActive;

  bool _startedByFlip = false;
  int _lastHandledAutoStartSignal = 0;
  int _lastHandledControlSignal = 0;
  bool _showClockAndBattery = true;
  bool _flipClockMode = false;
  FlipClockTheme _flipClockTheme = FlipClockTheme.app;
  FlipClockTheme _lastNonAmoledFlipTheme = FlipClockTheme.classic;
  bool _horizonMode = false;
  HorizonTheme _horizonTheme = HorizonTheme.sageDawn;
  FocusRotationMode _rotationMode = FocusRotationMode.auto;
  bool _rotatedIsLandscape = true;
  bool _lastImmersiveChrome = false;
  bool _lastWindowFullScreen = false;
  bool _lastSyncedFlipFullScreen = false;
  int? _batteryLevel;
  bool _charging = false;
  int _lastBatteryPollMs = 0;
  bool _orientationUnlocked = true;
  FocusRotationMode _lastAppliedRotationMode = FocusRotationMode.auto;
  bool _lastAppliedRotatedIsLandscape = true;
  static const String _clockBatteryPrefKey = 'saaty_pomo_show_clock_battery';
  static const String _flipClockPrefKey = 'saaty_pomo_flip_clock_mode';
  static const String _flipClockThemePrefKey = 'saaty_pomo_flip_clock_theme';
  static const String _horizonPrefKey = 'saaty_pomo_horizon_view_mode';
  static const String _horizonThemePrefKey = 'saaty_pomo_horizon_theme';
  final FlipFocusService _flipService = FlipFocusService();
  PlatformCapabilities get _caps => AppDependencies.current.capabilities;
  bool get _supportsHardMode => _caps.supportsHardMode;
  late TextEditingController _taskCtrl;
  StreamSubscription<PomodoroCompletion>? _completions;

  /// True while the completion sheet is open, so a rebuild cannot raise a
  /// second copy of it (#166).
  bool _decisionOpen = false;

  @override
  void initState() {
    _applyOrientation();
    super.initState();
    _loadClockBatteryPref();
    _loadFlipClockPref();
    if (_caps.supportsBatteryLevel) {
      _refreshBatteryLevel();
    }
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_onSessionChanged);
    _completions = _session.completions.listen(_onPhaseCompleted);
    _session.setHardMode(
      _caps.effectiveHardMode(widget.settings.hardModeDefault),
    );
    _taskCtrl = TextEditingController(text: widget.currentTask);
    _syncFlipListener();
    _maybeHandleAutoStartSignal();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    _maybePollBattery();
    _maybeShowDecision();
    // Handle Escape from MainShell clearing flipClockFullScreen externally.
    if (_lastSyncedFlipFullScreen &&
        (_flipClockMode || _horizonMode) &&
        widget.cinemaMode &&
        !_oledAodMode &&
        !_session.flipClockFullScreen) {
      _lastSyncedFlipFullScreen = false;
      if (_horizonMode) {
        _setHorizonMode(false);
      } else {
        _setFlipClockMode(false);
      }
    }
    // A session that stopped by any route leaves the always-on view with it.
    if (!_running && _oledAodMode) _setOledAodMode(false);
    _syncFullScreenChrome();
    setState(() {});
  }

  void _syncFlipListener() {
    if (!_caps.supportsFlipToFocus) {
      _flipService.stop();
      return;
    }
    if (widget.settings.flipToFocusEnabled) {
      if (!_flipService.isListening) {
        _flipService.start(
          onFaceDown: _onPhoneFlippedDown,
          onFaceUp: _onPhoneFlippedUp,
        );
      }
    } else {
      _flipService.stop();
    }
  }

  void _onPhoneFlippedDown() {
    if (!mounted) return;
    if (!_running) {
      _startedByFlip = true;
      SoundService.flipDetected();
      HapticService.medium();
      _session.startFocusSessionNow();
    }
  }

  void _onPhoneFlippedUp() {
    if (!mounted || !_running) return;
    if (_effectiveHardMode && _phase == PomodoroPhase.focus) {
      SoundService.warning();
      HapticService.error();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '🔒 أنت في الوضع الصارم — اقلب الهاتف مجدداً لمتابعة التركيز!',
          ),
          duration: Duration(seconds: 3),
        ),
      );
    } else if (_startedByFlip) {
      _startedByFlip = false;
      _toggleStartPause();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncFlipListener();
      unawaited(
        _session.handleAppResumed().then((brokeHardMode) {
          if (!brokeHardMode || !mounted) return;
          SoundService.warning();
          HapticService.error();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '⚠️ غادرت التطبيق أثناء الوضع الصارم — تم إلغاء بونص +25% XP لهذه الجلسة.',
              ),
              duration: Duration(seconds: 4),
            ),
          );
        }),
      );
    } else if (state == AppLifecycleState.paused) {
      if (!_running) _flipService.stop();
      unawaited(_session.handleAppPaused());
    }
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cinemaMode != widget.cinemaMode) {
      _applyOrientation();
      _syncFullScreenChrome(deferSessionNotify: true);
    }
    if (oldWidget.currentTask != widget.currentTask &&
        _taskCtrl.text != widget.currentTask) {
      _taskCtrl.text = widget.currentTask;
    }
    if (oldWidget.settings.flipToFocusEnabled !=
        widget.settings.flipToFocusEnabled) {
      _syncFlipListener();
    }
    if (!_running &&
        oldWidget.settings.hardModeDefault != widget.settings.hardModeDefault) {
      _session.setHardMode(
        _caps.effectiveHardMode(widget.settings.hardModeDefault),
      );
    }
    if (!_running &&
        oldWidget.settings.focusMinutes != widget.settings.focusMinutes) {
      _session.syncPhaseLengthFromSettings();
    }
    if (widget.pomodoroControlSignal > _lastHandledControlSignal) {
      _lastHandledControlSignal = widget.pomodoroControlSignal;
      final command = widget.pomodoroControlCommand;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (command == PomodoroControlCommand.toggleStartPause) {
          _toggleStartPause();
        }
      });
    }
    _maybeHandleAutoStartSignal();
  }

  /// The tray, the overlay alarm or a widget tap can ask for a session. The
  /// controller starts it; this screen only consumes the signal.
  void _maybeHandleAutoStartSignal() {
    if (_running ||
        widget.autoStartPomodoroSignal <= _lastHandledAutoStartSignal) {
      return;
    }
    _lastHandledAutoStartSignal = widget.autoStartPomodoroSignal;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_running) _session.startFocusSessionNow();
    });
  }

  @override
  void dispose() {
    if (_lastImmersiveChrome) {
      _lastImmersiveChrome = false;
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    if (_lastWindowFullScreen) {
      _lastWindowFullScreen = false;
      unawaited(AppDependencies.current.window.setFullScreen(false));
    }
    if (_rotationMode != FocusRotationMode.auto) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
        ]),
      );
    }
    WidgetsBinding.instance.removeObserver(this);
    _flipService.stop();
    unawaited(_completions?.cancel());
    _session.removeListener(_onSessionChanged);
    _taskCtrl.dispose();
    super.dispose();
  }

  int _phaseTotalSec() => _session.phaseTotalSec();

  /// Draws a phase that just finished. The session is already recorded by the
  /// controller; this only shows it.
  Future<void> _onPhaseCompleted(PomodoroCompletion done) async {
    if (!mounted) return;
    if (_oledAodMode) _setOledAodMode(false);
    final totalRounds = done.totalRounds;
    if (!done.finishedFocus) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'انتهت الراحة — جاهز للجولة ${done.nextRoundIndex} من $totalRounds؟ 🔔',
          ),
        ),
      );
      return;
    }

    final activeGoal = _goalById(done.goalId);
    final activeMilestone = _milestoneById(done.goalId, done.milestoneId);
    final updatedGoalMin = activeGoal != null
        ? activeGoal.totalLoggedMinutes + done.durationMinutes
        : null;
    final res = await SaatyCutsceneOverlay.showPomodoroVictory(
      context,
      durationMinutes: done.durationMinutes,
      xpEarned: done.xpEarned,
      nextPhaseLabel: PomodoroService.phaseLabelArabic(done.nextPhase),
      cycleCompleted: done.cycleCompleted,
      roundIndex: done.roundIndex,
      totalRounds: totalRounds,
      goalTitle: activeGoal?.title,
      goalTotalMinutes: updatedGoalMin,
      milestoneText: activeMilestone?.text,
      milestoneCanComplete: activeMilestone != null && !activeMilestone.done,
      hardMode: done.hardMode,
      accessoryKey: widget.settings.mascotAccessory,
    );
    if (!mounted || res == null) return;
    if (res.markMilestoneDone &&
        activeGoal != null &&
        activeMilestone != null) {
      widget.onToggleMilestone?.call(activeGoal.id, activeMilestone.id, true);
    }
    if (res.action == 'start_break') {
      _toggleStartPause();
    } else if (res.action == 'journal') {
      _openSessionJournalCheckin(
        taskText: done.taskText,
        durationMinutes: done.durationMinutes,
        startedAt: done.startedAt,
        goalId: activeGoal?.id,
      );
    }
  }

  /// Finishes the current subtask without stopping the timer and carries the
  /// rest of the Pomodoro on another one. [markDone] ticks the subtask off on
  /// the way out.
  Future<void> _switchSubtask(
    BuildContext context, {
    bool markDone = false,
  }) async {
    HapticService.tap();
    final goalId = widget.currentGoalId;
    final milestoneId = widget.currentMilestoneId;
    if (markDone && goalId != null && milestoneId != null) {
      SoundService.milestoneDone();
      widget.onToggleMilestone?.call(goalId, milestoneId, true);
    }
    _session.closeActiveSegment();
    if (mounted) setState(() {});
    await _openGoalMilestonePicker(context);
  }

  Goal? get _selectedGoal => _goalById(widget.currentGoalId);

  GoalMilestone? get _selectedMilestone =>
      _milestoneById(widget.currentGoalId, widget.currentMilestoneId);

  Goal? _goalById(String? id) {
    if (id == null) return null;
    for (final g in widget.goals) {
      if (g.id == id) return g;
    }
    return null;
  }

  GoalMilestone? _milestoneById(String? goalId, String? milestoneId) {
    final g = _goalById(goalId);
    if (g == null || milestoneId == null) return null;
    for (final m in g.milestones) {
      if (m.id == milestoneId) return m;
    }
    return null;
  }

  Future<void> _openGoalMilestonePicker(BuildContext context) {
    return showGoalMilestonePicker(
      context: context,
      goals: widget.goals,
      currentGoalId: widget.currentGoalId,
      currentMilestoneId: widget.currentMilestoneId,
      taskController: _taskCtrl,
      onGoalChanged: widget.onGoalChanged,
      onMilestoneChanged: widget.onMilestoneChanged,
      onTaskChanged: widget.onTaskChanged,
    );
  }

  Future<void> _openManualPomodoroSheet(BuildContext context) {
    return showManualPomodoroSheet(
      context: context,
      settings: widget.settings,
      goals: widget.goals,
      currentGoalId: widget.currentGoalId,
      currentMilestoneId: widget.currentMilestoneId,
      taskController: _taskCtrl,
      onRecordPomodoroSession: _session.recordPomodoroSession,
      onStatsUpdated: _session.addFocusStats,
    );
  }

  Future<void> _requestStopOrPause() async {
    if (_running && _effectiveHardMode && _phase == PomodoroPhase.focus) {
      SoundService.warning();
      HapticService.medium();
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: const Text('أنت في الوضع الصارم 🔒'),
          content: const Text(
            'هل تريد حقاً إيقاف الجلسة؟ ستفقد بونص +25% XP لهذه الجلسة.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(false),
              child: const Text('متابعة التركيز'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dCtx).colorScheme.error,
              ),
              onPressed: () => Navigator.of(dCtx).pop(true),
              child: const Text('إيقاف على أي حال'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      _session.markHardModeBroken();
    }
    _toggleStartPause();
  }

  void _toggleStartPause() {
    if (_running && _oledAodMode) _setOledAodMode(false);
    _session.toggleStartPause();
  }

  /// The new-set action behind the round indicator (#171).
  ///
  /// It confirms first, because the likeliest misreading is that starting a new
  /// set cancels the session that is running. It does not: only the counter
  /// moves, and the session keeps its own timer and its own row.
  Future<void> _startNewSet() async {
    final totalRounds = widget.settings.pomodoroRounds;
    final roundIndex = (_session.focusDoneInCycle + 1).clamp(1, totalRounds);
    final confirmed = await showNewSetSheet(
      context,
      roundIndex: roundIndex,
      totalRounds: totalRounds,
      sessionRunning: _session.sessionInProgress,
    );
    if (confirmed != true || !mounted) return;
    await _session.startNewSet();
  }

  /// The completion screen for a finished focus phase (#166).
  ///
  /// With overtime on the session no longer counts up past zero: the clock
  /// stops and this asks what to do. Extra time, the break, skipping it, or the
  /// journal entry are all one tap away, and the session is recorded when the
  /// user leaves the screen.
  Future<void> _maybeShowDecision() async {
    if (_decisionOpen || !mounted) return;
    if (!widget.settings.overtimeEnabled) return;
    if (!_session.awaitingDecision) return;
    _decisionOpen = true;
    final totalRounds = widget.settings.pomodoroRounds;
    final roundIndex =
        (_session.focusDoneInCycle + 1).clamp(1, totalRounds);
    final next = PomodoroService.advance(
      finished: PomodoroPhase.focus,
      focusDoneInCycle: _session.focusDoneInCycle,
      roundsPerCycle: totalRounds,
    );
    final nextMinutes = next.phase == PomodoroPhase.longBreak
        ? widget.settings.longBreakMinutes
        : widget.settings.shortBreakMinutes;
    final minutesSoFar = PomodoroService.elapsedMinutes(
      sessionTotalSec: _sessionTotalSec,
      remainingSec: _remainingSec,
    );
    final decision = await showSessionCompletionSheet(
      context,
      minutesSoFar: minutesSoFar,
      roundIndex: roundIndex,
      totalRounds: totalRounds,
      nextPhaseLabel: PomodoroService.phaseLabelArabic(next.phase),
      nextPhaseMinutes: nextMinutes,
    );
    _decisionOpen = false;
    if (!mounted || decision == null) return;
    switch (decision.action) {
      case SessionDecisionAction.extend:
        await _session.extendFocus(decision.minutes);
      case SessionDecisionAction.startBreak:
        await _session.completeAwaiting(skipBreak: false);
        if (!mounted) return;
        _toggleStartPause();
      case SessionDecisionAction.skipBreak:
        await _session.completeAwaiting(skipBreak: true);
      case SessionDecisionAction.journal:
        final startedAt = DateTime.now().subtract(
          Duration(minutes: minutesSoFar),
        );
        await _session.completeAwaiting(skipBreak: false);
        if (!mounted) return;
        _openSessionJournalCheckin(
          taskText: widget.currentTask,
          durationMinutes: minutesSoFar,
          startedAt: startedAt,
          goalId: widget.currentGoalId,
        );
    }
  }

  /// The end control on the full-screen timer, resolved the same way the
  /// desktop card resolves its own (#169): during a break it skips the break,
  /// with overtime on it ends and banks the session, and with overtime off the
  /// phase has already ended by itself so ending early can only mean
  /// discarding it. No control labelled "إنهاء الجلسة" may throw a session
  /// away, which is what the full-screen X used to do.
  Future<void> _endFocus() async {
    switch (sessionEndActionFor(
      phase: _phase,
      overtimeEnabled: widget.settings.overtimeEnabled,
    )) {
      case SessionEndAction.skipBreak:
        _skipBreak();
      case SessionEndAction.endSession:
        await _session.endSession();
      case SessionEndAction.discardSession:
        await _resetTimer();
    }
  }

  Future<void> _resetTimer() async {
    final hasProgress =
        _running || _remainingSec < _sessionTotalSec || _loggedFocusMinutes > 0;
    if (hasProgress && mounted) {
      HapticService.error();
      // A session that has not reached the 25-minute floor is recorded as time
      // and nothing else, and the confirmation has to say so before the tap
      // rather than surprise him in the log afterwards.
      final elapsedSec = (_sessionTotalSec - _remainingSec).clamp(0, 1 << 31);
      final isShortSession =
          elapsedSec < StreakService.minStreakSessionMinutes * 60;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: const Text('إلغاء جلسة البومودورو؟'),
          content: Text(
            cancelSessionConfirmBody(isShortSession: isShortSession),
          ),
          actions: [
            TextButton(
              onPressed: () {
                HapticService.tap();
                Navigator.of(dCtx).pop(false);
              },
              child: const Text('متابعة الجلسة'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                HapticService.error();
                Navigator.of(dCtx).pop(true);
              },
              child: const Text('إلغاء الجلسة'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    } else {
      HapticService.tap();
    }
    SoundService.focusPause();
    if (_oledAodMode) _setOledAodMode(false);
    _session.resetCurrentPhase();
  }

  void _skipBreak() {
    HapticService.tap();
    _session.skipBreak();
  }

  /// One-tap start: begins a focus Pomodoro session right away.
  void _startPomodoroNow() {
    if (_session.isRemoteControlled) return;
    _session.startFocusSessionNow();
  }

  bool get _hasCrossDeviceBanner =>
      _session.remoteEndedPlatform != null ||
      _session.isRemoteControlled ||
      _session.isHandoffRequestedByMe ||
      _session.canRequestHandoff;

  Widget _buildCrossDeviceBanner(
    BuildContext context, {
    bool showClockAndTask = false,
  }) {
    return CrossDeviceSessionBanner(
      role: _session.crossDeviceRole,
      canRequestHandoff: _session.canRequestHandoff,
      isHandoffRequestedByMe: _session.isHandoffRequestedByMe,
      canAcceptRemoteHandoff: _session.canAcceptRemoteHandoff,
      isRemoteLeaseStale: _session.isRemoteLeaseStale,
      remoteOwnerPlatform: _session.remoteOwnerPlatform,
      remainingClock: showClockAndTask ? _desktopClock(_remainingSec) : null,
      taskText: showClockAndTask && widget.currentTask.trim().isNotEmpty
          ? widget.currentTask.trim()
          : null,
      onRequestHandoff: () => unawaited(_session.requestHandoff()),
      onCancelHandoff: () => unawaited(_session.cancelHandoffRequest()),
      onAcceptHandoff: () => unawaited(_session.acceptHandoff()),
      onTakeOverStale: () => unawaited(_session.takeOverStaleLease()),
      onTakeBackYielded: () => unawaited(_session.takeBackYieldedSession()),
      remoteEndedPlatform: _session.remoteEndedPlatform,
      onDismissRemoteEnded: _session.dismissRemoteEndedNote,
    );
  }

  Future<void> _loadClockBatteryPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_clockBatteryPrefKey);
      if (saved != null && mounted) {
        setState(() => _showClockAndBattery = saved);
      }
    } catch (_) {}
  }

  Future<void> _loadFlipClockPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedMode = prefs.getBool(_flipClockPrefKey);
      final savedThemeKey = prefs.getString(_flipClockThemePrefKey);
      final savedTheme = FlipClockTheme.fromKey(savedThemeKey);
      final savedHorizonMode = prefs.getBool(_horizonPrefKey);
      final savedHorizonThemeKey = prefs.getString(_horizonThemePrefKey);
      final savedHorizonTheme = HorizonTheme.fromKey(savedHorizonThemeKey);
      if (mounted) {
        setState(() {
          if (savedHorizonMode != null) _horizonMode = savedHorizonMode;
          _horizonTheme = savedHorizonTheme;
          if (savedMode != null) _flipClockMode = savedMode;
          if (_horizonMode && _flipClockMode) {
            _flipClockMode = false;
          }
          _flipClockTheme = savedTheme;
          if (savedTheme != FlipClockTheme.amoled) {
            _lastNonAmoledFlipTheme = savedTheme;
          }
        });
        _syncFullScreenChrome();
      }
    } catch (_) {}
  }

  void _setFlipClockMode(bool enabled) {
    final clearHorizon = enabled && _horizonMode;
    if (_flipClockMode == enabled && !clearHorizon) return;
    setState(() {
      _flipClockMode = enabled;
      if (enabled) _horizonMode = false;
    });
    _syncFullScreenChrome();
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_flipClockPrefKey, enabled);
        if (clearHorizon) {
          await prefs.setBool(_horizonPrefKey, false);
        }
      } catch (_) {}
    }());
  }

  void _setHorizonMode(bool enabled) {
    final clearFlip = enabled && _flipClockMode;
    if (_horizonMode == enabled && !clearFlip) return;
    setState(() {
      _horizonMode = enabled;
      if (enabled) _flipClockMode = false;
    });
    _syncFullScreenChrome();
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_horizonPrefKey, enabled);
        if (clearFlip) {
          await prefs.setBool(_flipClockPrefKey, false);
        }
      } catch (_) {}
    }());
  }

  void _setHorizonTheme(HorizonTheme theme) {
    if (_horizonTheme == theme) return;
    setState(() => _horizonTheme = theme);
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_horizonThemePrefKey, theme.key);
      } catch (_) {}
    }());
  }

  void _setFlipClockTheme(FlipClockTheme theme) {
    if (_flipClockTheme == theme) return;
    setState(() {
      _flipClockTheme = theme;
      if (theme != FlipClockTheme.amoled) {
        _lastNonAmoledFlipTheme = theme;
      }
    });
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_flipClockThemePrefKey, theme.key);
      } catch (_) {}
    }());
  }

  void _toggleFlipClockAmoled() {
    if (_flipClockTheme == FlipClockTheme.amoled) {
      _setFlipClockTheme(_lastNonAmoledFlipTheme);
    } else {
      _setFlipClockTheme(FlipClockTheme.amoled);
    }
  }

  void _syncFullScreenChrome({bool deferSessionNotify = false}) {
    final immersiveFocus =
        widget.cinemaMode && (_flipClockMode || _horizonMode) && !_oledAodMode;
    _lastSyncedFlipFullScreen = immersiveFocus;
    if (deferSessionNotify) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _session.setFlipClockFullScreen(_lastSyncedFlipFullScreen);
        }
      });
    } else {
      _session.setFlipClockFullScreen(immersiveFocus);
    }

    final wantImmersive = _oledAodMode || immersiveFocus;
    if (wantImmersive != _lastImmersiveChrome) {
      _lastImmersiveChrome = wantImmersive;
      unawaited(
        SystemChrome.setEnabledSystemUIMode(
          wantImmersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
        ),
      );
    }

    final wantWindowFullScreen =
        _caps.isDesktop && (_oledAodMode || immersiveFocus);
    if (wantWindowFullScreen != _lastWindowFullScreen) {
      _lastWindowFullScreen = wantWindowFullScreen;
      unawaited(
        AppDependencies.current.window.setFullScreen(wantWindowFullScreen),
      );
    }
  }

  Future<void> _refreshBatteryLevel() async {
    if (!_caps.supportsBatteryLevel) return;
    _lastBatteryPollMs = DateTime.now().millisecondsSinceEpoch;
    final pct = await HardModeService.getBatteryLevel();
    final charging = await HardModeService.isCharging();
    if (!mounted) return;
    if (pct != null || charging != _charging) {
      setState(() {
        if (pct != null) _batteryLevel = pct;
        _charging = charging;
      });
    }
  }

  /// Keeps the pill honest during a session instead of freezing at the value
  /// it had when the session started.
  void _maybePollBattery() {
    if (!_showClockAndBattery || !_caps.supportsBatteryLevel) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastBatteryPollMs < 30000) return;
    _lastBatteryPollMs = nowMs;
    unawaited(_refreshBatteryLevel());
  }

  Widget _buildClockBatteryPill() {
    if (!_showClockAndBattery) return const SizedBox.shrink();
    return ClockPill(
      time: DateTime.now(),
      batteryPercent: _caps.supportsBatteryLevel ? _batteryLevel : null,
      charging: _charging,
    );
  }

  void _setOledAodMode(bool enabled) {
    if (_oledAodMode == enabled) return;
    _session.setAodActive(enabled);
    _applyOrientation();
    _syncFullScreenChrome();
  }

  /// Portrait everywhere except the full-screen focus views, where the user
  /// can cycle between auto-rotation, forced orientation, and locked rotation.
  void _applyOrientation({bool force = false}) {
    final unlocked = _oledAodMode || widget.cinemaMode;
    if (!unlocked) {
      _rotationMode = FocusRotationMode.auto;
    }
    if (!force &&
        unlocked == _orientationUnlocked &&
        _rotationMode == _lastAppliedRotationMode &&
        _rotatedIsLandscape == _lastAppliedRotatedIsLandscape) {
      return;
    }
    _orientationUnlocked = unlocked;
    _lastAppliedRotationMode = _rotationMode;
    _lastAppliedRotatedIsLandscape = _rotatedIsLandscape;

    final List<DeviceOrientation> orientations;
    if (!unlocked) {
      orientations = const [DeviceOrientation.portraitUp];
    } else {
      switch (_rotationMode) {
        case FocusRotationMode.auto:
          orientations = const [
            DeviceOrientation.portraitUp,
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ];
          break;
        case FocusRotationMode.forceRotated:
          orientations = _rotatedIsLandscape
              ? const [
                  DeviceOrientation.landscapeLeft,
                  DeviceOrientation.landscapeRight,
                ]
              : const [DeviceOrientation.portraitUp];
          break;
        case FocusRotationMode.locked:
          orientations = _rotatedIsLandscape
              ? const [DeviceOrientation.landscapeLeft]
              : const [DeviceOrientation.portraitUp];
          break;
      }
    }
    unawaited(SystemChrome.setPreferredOrientations(orientations));
  }

  void _cycleFocusRotation(BuildContext context) {
    final isCurrentlyPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    setState(() {
      switch (_rotationMode) {
        case FocusRotationMode.auto:
          _rotatedIsLandscape = isCurrentlyPortrait;
          _rotationMode = FocusRotationMode.forceRotated;
          SoundService.select();
          HapticService.select();
          break;
        case FocusRotationMode.forceRotated:
          _rotationMode = FocusRotationMode.locked;
          SoundService.lockClick();
          HapticService.medium();
          break;
        case FocusRotationMode.locked:
          _rotationMode = FocusRotationMode.auto;
          SoundService.select();
          HapticService.tap();
          break;
      }
      _applyOrientation(force: true);
    });
  }

  /// Pure-black AMOLED Always-On Focus Mode with slow minute-based pixel shift
  /// to protect OLED panels from burn-in while keeping the countdown visible.
  String _oledTaskText() {
    final goalTitle = _selectedGoal?.title;
    final subTitle = _selectedMilestone?.text;
    return goalTitle != null
        ? (subTitle != null ? '$goalTitle • $subTitle' : goalTitle)
        : _taskCtrl.text.trim();
  }

  Widget _buildOledAodView(BuildContext context) {
    return HomeOledAodView(
      remainingSec: _remainingSec,
      phase: _phase,
      effectiveHardMode: _effectiveHardMode,
      flipClockMode: _flipClockMode,
      taskText: _oledTaskText(),
      onExit: () => _setOledAodMode(false),
    );
  }

  /// Full-screen, calm focus view shown while a focus session runs.
  /// The desktop home: four stat cards, then the timer as the hero at seven
  /// twelfths beside the day timeline at five twelfths.
  Widget _buildDesktop(BuildContext context, SaatyMetrics metrics) {
    final now = DateTime.now();
    final todayKey = formatDateKey(now);
    final interval = normalizeCheckinInterval(
      widget.settings.checkinIntervalHours,
    );
    final slotStarts = buildDaySlotStarts(
      widget.settings.startHour,
      widget.settings.endHour,
      interval,
    );
    final todayLogs = widget.entries.where((e) => e.date == todayKey).toList();
    final currentSlot =
        now.hour < widget.settings.startHour ||
            now.hour > widget.settings.endHour
        ? now.hour
        : slotStartForHour(now.hour, widget.settings.startHour, interval);

    final isBreak = _phase != PomodoroPhase.focus;
    final canEndFocus = !isBreak && _sessionInProgress;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: DesktopHomeGrid(
        statRow: DesktopStatRow(
          cards: [
            DesktopStatCard(
              label: 'تركيز اليوم',
              value: _desktopHours(widget.focusMinutesToday),
              unit: 'ساعة',
            ),
            DesktopStatCard(
              label: 'جلسات مكتملة',
              value: '${widget.pomodorosToday}',
              unit: 'جلسة',
            ),
            DesktopStatCard(
              label: 'أطول سلسلة',
              value: '${widget.currentStreak}',
              unit: 'يوم',
            ),
            // There is no energy reading in the app yet, so the card shows an
            // empty state rather than a plausible-looking percentage.
            const DesktopStatCard(label: 'الطاقة الآن'),
          ],
        ),
        timerCard: DesktopTimerCard(
          phaseLabel: _session.isYielded
              ? 'تم النقل إلى ${remotePlatformArabicLabel(_session.remoteOwnerPlatform)}'
              : (_session.isFollower
                    ? 'جارية على ${remotePlatformArabicLabel(_session.remoteOwnerPlatform)}'
                    : (_session.phase == PomodoroPhase.focus
                          ? 'جلسة تركيز'
                          : 'راحة')),
          sessionLabel: null,
          remaining: _desktopClock(_remainingSec),
          // Past zero the same number is time added, not time left.
          clockLabel: _remainingSec < 0 ? 'إضافي' : 'متبقي',
          taskName: widget.currentTask.isEmpty
              ? 'ما الذي تعمل عليه؟'
              : widget.currentTask,
          meta: '${widget.settings.focusMinutes} دقيقة',
          progress: _sessionTotalSec == 0
              ? 0
              : (1 - _remainingSec / _sessionTotalSec).clamp(0.0, 1.0),
          isRunning: _session.isYielded ? false : _session.running,
          primaryLabel: isBreak
              ? (_running ? 'إيقاف الراحة' : 'ابدأ الراحة')
              : (_running ? 'إيقاف مؤقت' : 'ابدأ بومودورو'),
          endLabel: sessionEndLabelFor(
            phase: _phase,
            overtimeEnabled: widget.settings.overtimeEnabled,
          ),
          onToggle: _session.isRemoteControlled ? null : _toggleStartPause,
          onEnd: _session.isRemoteControlled
              ? null
              : (isBreak || canEndFocus ? _endFocus : null),
          onTaskChanged:
              _session.isRemoteControlled ? null : widget.onTaskChanged,
          currentGoalId: widget.currentGoalId,
          goals: [
            for (final goal in widget.goals)
              DesktopTimerGoal(id: goal.id, label: goal.title),
          ],
          onGoalChanged:
              _session.isRemoteControlled ? null : widget.onGoalChanged,
          onMinimize: _caps.supportsMiniMode
              ? () => unawaited(AppDependencies.current.miniMode.toggle())
              : null,
          isRemoteControlled: _session.isRemoteControlled,
          crossDeviceBanner: _hasCrossDeviceBanner
              ? _buildCrossDeviceBanner(context)
              : null,
          footerChips: _buildTabletFocusChips(context),
          flipClockMode: _flipClockMode,
          flipClockTheme: _flipClockTheme,
          onToggleFlipClock: () {
            HapticService.select();
            _setFlipClockMode(!_flipClockMode);
          },
          onOpenFlipClockFullScreen: () {
            HapticService.select();
            _setFlipClockMode(true);
            _session.setCinemaMode(true);
          },
          onOpenHorizonFullScreen: () {
            HapticService.select();
            _setHorizonMode(true);
            _session.setCinemaMode(true);
          },
        ),
        timelineCard: _desktopTimeline(
          context,
          slotStarts: slotStarts,
          interval: interval,
          currentSlot: currentSlot,
          todayLogs: todayLogs,
        ),
        extraRows: [
          DesktopGridRow(
            cells: [
              DesktopCell(
                4,
                DesktopCountdownCard(
                  countdowns: widget.countdowns,
                  onAdd: widget.onSaveCountdown == null
                      ? null
                      : () => _openCountdownEditor(context, null),
                  onEdit: widget.onSaveCountdown == null
                      ? null
                      : (countdown) => _openCountdownEditor(context, countdown),
                ),
              ),
              // The remaining eight columns stay empty on purpose: the card
              // keeps its own width instead of being stretched into a band.
              const DesktopCell(8, SizedBox.shrink()),
            ],
          ),
        ],
      ),
    );
  }

  /// Opens the countdown editor and hands what came back to the controller.
  Future<void> _openCountdownEditor(
    BuildContext context,
    Countdown? existing,
  ) async {
    final save = widget.onSaveCountdown;
    if (save == null) return;
    final edit = await showCountdownEditor(context, existing: existing);
    if (edit == null) return;
    if (edit.delete) {
      if (existing != null) await widget.onDeleteCountdown?.call(existing.id);
      return;
    }
    await save(existing, edit.title, edit.date, edit.emoji);
  }

  static String _desktopClock(int seconds) =>
      PomodoroService.formatClock(seconds);

  static String _desktopHours(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h' : '$h:${m.toString().padLeft(2, '0')}';
  }

  Widget _desktopTimeline(
    BuildContext context, {
    required List<int> slotStarts,
    required int interval,
    required int currentSlot,
    required List<JournalEntry> todayLogs,
  }) {
    final palette = SaatyPaletteScope.paletteOf(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
        border: Border.all(color: palette.border, width: SaatyShape.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'فترات اليوم',
                style: SaatyType.headingStyle(palette.inkPrimary, size: 15),
              ),
              const Spacer(),
              Text(
                '${slotStarts.length} فترة',
                style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < slotStarts.length; i++)
            DesktopTimelineRow(
              time: '${slotStarts[i].toString().padLeft(2, '0')}:00',
              status: _desktopSlotStatus(slotStarts[i], interval, todayLogs),
              category: _desktopSlotCategory(
                slotStarts[i],
                interval,
                todayLogs,
              ),
              current: slotStarts[i] == currentSlot,
              showRail: i != slotStarts.length - 1,
            ),
        ],
      ),
    );
  }

  String _desktopSlotStatus(int slot, int interval, List<JournalEntry> logs) {
    final matches = logs
        .where((e) => e.hour >= slot && e.hour < slot + interval)
        .toList();
    if (matches.isEmpty) return 'فترة فارغة';
    return matches.map((e) => e.text).where((t) => t.isNotEmpty).join(' · ');
  }

  String _desktopSlotCategory(int slot, int interval, List<JournalEntry> logs) {
    final matches = logs
        .where((e) => e.hour >= slot && e.hour < slot + interval)
        .toList();
    if (matches.isEmpty) return 'فارغة';
    return matches.first.category;
  }

  Widget _buildCinemaView(BuildContext context) {
    return HomeCinemaView(
      remainingSec: _remainingSec,
      phase: _phase,
      running: _running,
      effectiveHardMode: _effectiveHardMode,
      hardModeBroken: _session.hardModeBroken,
      oledAodMode: _oledAodMode,
      flipClockMode: _flipClockMode,
      flipClockTheme: _flipClockTheme,
      horizonMode: _horizonMode,
      horizonTheme: _horizonTheme,
      focusDoneInCycle: _session.focusDoneInCycle,
      phaseTotalSec: _phaseTotalSec(),
      taskText: _taskCtrl.text.trim(),
      selectedGoal: _selectedGoal,
      selectedMilestone: _selectedMilestone,
      settings: widget.settings,
      showClockAndBattery: _showClockAndBattery,
      doubleTapToAmoled: widget.settings.doubleTapToAmoled,
      clockPill: _buildClockBatteryPill(),
      aodView: _buildOledAodView(context),
      onSetOledAodMode: _setOledAodMode,
      onSetFlipClockMode: _setFlipClockMode,
      onSelectFlipClockTheme: _setFlipClockTheme,
      onToggleFlipClockAmoled: _toggleFlipClockAmoled,
      onSetHorizonMode: _setHorizonMode,
      onSelectHorizonTheme: _setHorizonTheme,
      rotationMode: _rotationMode,
      rotatedIsLandscape: _rotatedIsLandscape,
      onCycleRotation: _caps.supportsScreenRotation
          ? () => _cycleFocusRotation(context)
          : null,
      isDesktop: _caps.isDesktop,
      onNotifyFloatingTimer: _session.refreshFloatingTimer,
      onRequestStopOrPause: _requestStopOrPause,
      onOpenGoalMilestonePicker: () => _openGoalMilestonePicker(context),
      canSplitSession: _sessionInProgress && _phase == PomodoroPhase.focus,
      segmentMinutes: _session.segmentMinutes,
      onSwitchSubtask: () => _switchSubtask(context),
      onCompleteSubtaskAndSwitch: () => _switchSubtask(context, markDone: true),
      onReset: _resetTimer,
      onStartNewSet: _startNewSet,
      onEndSession: _endFocus,
      endLabel: sessionEndLabelFor(
        phase: _phase,
        overtimeEnabled: widget.settings.overtimeEnabled,
      ),
      onSaveSession: _saveSessionToJournal,
      onMinimizeTimer: _session.minimizeTimer,
      isRemoteControlled: _session.isRemoteControlled,
      crossDeviceBanner: _hasCrossDeviceBanner
          ? _buildCrossDeviceBanner(context)
          : null,
      onExitRemoteView: () => _session.setCinemaMode(false),
    );
  }

  /// Android-only focus controls (Strict Mode & Flip to Focus) rendered inside
  /// the wide card layout so tablets keep full parity with phones while Windows
  /// desktop remains untouched.
  Widget? _buildTabletFocusChips(BuildContext context) {
    final showHardMode = _supportsHardMode;
    final showFlipToFocus =
        _caps.supportsFlipToFocus &&
        (widget.onFlipToFocusChanged != null ||
            widget.settings.flipToFocusEnabled);
    if (!showHardMode && !showFlipToFocus) return null;

    final palette = SaatyPaletteScope.paletteOf(context);
    final hardMode = _session.hardMode;
    final flipEnabled = widget.settings.flipToFocusEnabled;

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        if (showHardMode)
          FilterChip(
            key: const Key('tablet_hard_mode_chip'),
            selected: hardMode,
            onSelected: (v) {
              HapticService.select();
              SoundService.select();
              _session.setHardMode(v);
            },
            avatar: Icon(
              hardMode ? Icons.lock_rounded : Icons.lock_open_rounded,
              size: 15,
              color: hardMode ? Colors.white : palette.accent,
            ),
            label: Text(
              hardMode ? 'الوضع الصارم مفعّل (+25% XP)' : 'الوضع الصارم',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: hardMode ? Colors.white : palette.inkPrimary,
              ),
            ),
            selectedColor: const Color(0xFFDC2626),
            backgroundColor: palette.sidebar,
            side: BorderSide(
              color: hardMode ? const Color(0xFFDC2626) : palette.border,
            ),
            checkmarkColor: Colors.white,
            visualDensity: VisualDensity.compact,
          ),
        if (showFlipToFocus)
          widget.onFlipToFocusChanged != null
              ? FilterChip(
                  key: const Key('tablet_flip_to_focus_chip'),
                  selected: flipEnabled,
                  onSelected: (v) {
                    HapticService.select();
                    SoundService.select();
                    widget.onFlipToFocusChanged!(v);
                  },
                  avatar: Icon(
                    Icons.screen_rotation_rounded,
                    size: 15,
                    color: flipEnabled ? palette.accentOn : palette.accent,
                  ),
                  label: Text(
                    flipEnabled
                        ? 'اقلب الجهاز للتركيز مفعّل ↻'
                        : 'اقلب الجهاز للتركيز ↻',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: flipEnabled
                          ? palette.accentOn
                          : palette.inkPrimary,
                    ),
                  ),
                  selectedColor: palette.accent,
                  backgroundColor: palette.sidebar,
                  side: BorderSide(
                    color: flipEnabled ? palette.accent : palette.border,
                  ),
                  checkmarkColor: palette.accentOn,
                  visualDensity: VisualDensity.compact,
                )
              : Chip(
                  key: const Key('tablet_flip_to_focus_chip'),
                  avatar: Icon(
                    Icons.screen_rotation_rounded,
                    size: 15,
                    color: palette.accent,
                  ),
                  label: Text(
                    'اقلب الجهاز للتركيز ↻',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: palette.inkPrimary,
                    ),
                  ),
                  backgroundColor: palette.sidebar,
                  side: BorderSide(color: palette.border),
                  visualDensity: VisualDensity.compact,
                ),
      ],
    );
  }

  void _openSessionJournalCheckin({
    required String taskText,
    required int durationMinutes,
    required DateTime startedAt,
    required String? goalId,
  }) {
    final trimmed = taskText.trim();
    final summaryText = trimmed.isNotEmpty
        ? '$trimmed ($durationMinutes دقيقة)'
        : 'جلسة تركيز لمدة $durationMinutes دقيقة';
    final target = sessionCheckinTarget(
      startedAt: startedAt,
      startHour: widget.settings.startHour,
      interval: widget.settings.checkinIntervalHours,
    );
    widget.onOpenCheckin(
      hour: target.hour,
      dateKey: target.dateKey,
      prefillText: summaryText,
      prefillGoalId: goalId,
    );
  }

  Future<void> _saveSessionToJournal() async {
    if (!_sessionInProgress || _phase != PomodoroPhase.focus) return;
    HapticService.tap();
    // With overtime on, nothing ends the session but the user, so the end
    // control is what records it: one row, with the minutes actually spent.
    // The victory scene it raises offers the same journal check-in the save
    // button used to open directly.
    if (widget.settings.overtimeEnabled) {
      await _session.endSession();
      return;
    }
    final rawWorkedMin = PomodoroService.elapsedMinutes(
      sessionTotalSec: _phaseTotalSec(),
      remainingSec: _remainingSec,
    );
    if (rawWorkedMin < 1) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لم يمضِ دقيقة بعد لتسجيل الجلسة')),
        );
      }
      return;
    }
    final workedMin = rawWorkedMin.clamp(1, 24 * 60);
    final startedAt =
        _session.sessionStartedAt ??
        DateTime.now().subtract(Duration(minutes: workedMin));
    _openSessionJournalCheckin(
      taskText: _taskCtrl.text,
      durationMinutes: workedMin,
      startedAt: startedAt,
      goalId: widget.currentGoalId,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cinemaMode) return _buildCinemaView(context);
    final desktop = SaatyPaletteScope.maybeMetricsOf(context);
    if (desktop != null) return _buildDesktop(context, desktop);
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final todayKey = formatDateKey(now);
    final todayLogs = widget.entries.where((e) => e.date == todayKey).toList()
      ..sort((a, b) => b.hour.compareTo(a.hour));

    final interval = normalizeCheckinInterval(
      widget.settings.checkinIntervalHours,
    );
    final slotStarts = buildDaySlotStarts(
      widget.settings.startHour,
      widget.settings.endHour,
      interval,
    );
    final outsideDayRange =
        now.hour < widget.settings.startHour ||
        now.hour > widget.settings.endHour;
    final currentSpan = outsideDayRange ? 1 : interval;
    // Outside the configured day hours, show the real current hour instead
    // of clamping to the day start hour.
    final currentSlot = outsideDayRange
        ? now.hour
        : slotStartForHour(now.hour, widget.settings.startHour, interval);
    final slotMinutesLeft = minutesLeftInSlot(
      currentSlot,
      currentSpan,
      now.hour * 60 + now.minute,
    );
    final loggedSlots = slotStarts
        .where(
          (slot) =>
              todayLogs.any((e) => e.hour >= slot && e.hour < slot + interval),
        )
        .length;
    final totalSlots = slotStarts.isEmpty ? 1 : slotStarts.length;
    final progress = (loggedSlots / totalSlots).clamp(0.0, 1.0);
    final streak = widget.currentStreak;
    final loggedToday = todayLogs.isNotEmpty;

    // Saaty mood: happy, worried or sad.
    final String moodText;
    final String mascotAsset;
    final Color moodColor;
    if (loggedToday) {
      moodText =
          'عاش! سلسلتك $streak ${streak == 1 ? 'يوم' : 'أيام'} مستمرة 🔥';
      mascotAsset = 'mascot_welcome.json';
      moodColor = const Color(0xFF16A34A);
    } else if (streak > 0) {
      moodText =
          'سلسلتك $streak ${streak == 1 ? 'يوم' : 'أيام'} في خطر! سجّل دلوقتي ⏳';
      mascotAsset = 'mascot_hourly_nudge.json';
      moodColor = const Color(0xFFEA580C);
    } else if (widget.entries.isNotEmpty) {
      moodText = 'وحشتني.. ارجع ابدأ سلسلة جديدة اليوم';
      mascotAsset = 'mascot_empty_state.json';
      moodColor = const Color(0xFF2563EB);
    } else {
      moodText = 'ابدأ سلسلتك الأولى اليوم 🔥';
      mascotAsset = 'mascot_welcome.json';
      moodColor = cs.primary;
    }

    final currentEntry = todayLogs
        .where(
          (e) => e.hour >= currentSlot && e.hour < currentSlot + currentSpan,
        )
        .toList();
    final displaySlots = [...slotStarts];
    if (outsideDayRange &&
        currentEntry.isNotEmpty &&
        !displaySlots.contains(currentSlot)) {
      displaySlots.add(currentSlot);
      displaySlots.sort();
    }

    final update = widget.availableUpdate;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (update != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.primary.withOpacity(0.35)),
            ),
            child: Row(
              children: [
                Icon(Icons.system_update_rounded, color: cs.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تحديث جديد متاح (v${update.latestVersion}) 🚀',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                      Text(
                        'اضغط للتحميل من GitHub',
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onPrimaryContainer.withOpacity(0.8),
                        ),
                      ),
                      if (update.hasDirectInstaller)
                        GestureDetector(
                          onTap: () async {
                            HapticService.tap();
                            await _openUpdateUrl(update.releaseUrl);
                          },
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              'بتستخدم النسخة المحمولة؟ نزّل الـ ZIP من صفحة الإصدار',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.3,
                                decoration: TextDecoration.underline,
                                color: cs.onPrimaryContainer.withOpacity(0.9),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () async {
                    HapticService.tap();
                    await _openUpdateUrl(update.downloadUrl);
                  },
                  child: const Text('تحميل'),
                ),
                if (widget.onDismissUpdate != null)
                  IconButton(
                    tooltip: 'إغلاق',
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onDismissUpdate,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        // 1) Compact top summary: progress + streak + Saaty state
        HomeSummaryBanner(
          settings: widget.settings,
          mascotAsset: mascotAsset,
          loggedSlots: loggedSlots,
          moodText: moodText,
          moodColor: moodColor,
          progress: progress,
          totalSlots: totalSlots,
        ),
        const SizedBox(height: 12),

        if (_session.isRemoteControlled || _session.isHandoffRequestedByMe) ...[
          _buildCrossDeviceBanner(context, showClockAndTask: true),
          const SizedBox(height: 12),
        ],

        // 2) Hero card for the current period
        HomeCurrentPeriodCard(
          settings: widget.settings,
          caps: _caps,
          hardMode: _session.hardMode,
          supportsHardMode: _supportsHardMode,
          selectedGoal: _selectedGoal,
          selectedMilestone: _selectedMilestone,
          taskController: _taskCtrl,
          onTaskChanged: widget.onTaskChanged,
          onOpenCheckin: widget.onOpenCheckin,
          onOpenGoalMilestonePicker: () => _openGoalMilestonePicker(context),
          onOpenManualPomodoroSheet: () => _openManualPomodoroSheet(context),
          onStartPomodoro: _startPomodoroNow,
          onHardModeChanged: _session.setHardMode,
          currentSlot: currentSlot,
          currentSpan: currentSpan,
          minutesLeftInSlot: slotMinutesLeft,
          currentEntry: currentEntry,
        ),
        // 3) Countdown dates, above the period list so a morning with nothing
        // logged yet still has a reason to be here.
        const SizedBox(height: 12),
        HomeCountdownCard(
          countdowns: widget.countdowns,
          onAdd: widget.onSaveCountdown == null
              ? null
              : () => _openCountdownEditor(context, null),
          onEdit: widget.onSaveCountdown == null
              ? null
              : (countdown) => _openCountdownEditor(context, countdown),
          onDelete: widget.onDeleteCountdown == null
              ? null
              : (countdown) => widget.onDeleteCountdown!(countdown.id),
        ),
        if (widget.settings.journalEnabled) ...[
          const SizedBox(height: 16),

          HomePeriodSlotsList(
            displaySlots: displaySlots,
            currentSlot: currentSlot,
            interval: interval,
            outsideDayRange: outsideDayRange,
            todayLogs: todayLogs,
            focusMinutesToday: widget.focusMinutesToday,
            pomodorosToday: widget.pomodorosToday,
            todayCalendarEvents: widget.todayCalendarEvents,
            onOpenCheckin: widget.onOpenCheckin,
          ),
        ],
      ],
    );
  }
}
