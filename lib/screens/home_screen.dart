import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_models.dart';
import '../state/pomodoro_timer.dart';
import '../platform/platform.dart';
import '../services/flip_focus_service.dart';
import '../services/hard_mode_service.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import '../services/notification_service.dart';
import '../services/pomodoro_service.dart';
import '../services/update_check_service.dart';
import '../widgets/clock_pill.dart';
import 'home/home_cinema_view.dart';
import 'home/home_current_period_card.dart';
import 'home/home_period_slots_list.dart';
import 'home/goal_milestone_picker_modal.dart';
import 'home/home_summary_banner.dart';
import 'home/manual_pomodoro_modal.dart';
import 'home/home_oled_aod_view.dart';
import '../widgets/saaty_cutscene_overlay.dart';

/// Opens an update link in the system browser. On Windows the installer asset
/// downloads there, which is also where SmartScreen asks for confirmation.
Future<void> _openUpdateUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

class HomeScreen extends StatefulWidget {
  /// The live countdown owned by the app controller.
  final PomodoroTimer timer;
  final AppSettings settings;
  final List<JournalEntry> entries;
  final List<Goal> goals;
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
  final Future<int> Function({
    required int durationMinutes,
    String? goalId,
    String? milestoneId,
    String taskText,
    String? dateKey,
    bool isManual,
    bool hardMode,
    bool alreadyCountedMinutesInTodayStats,
    List<PomodoroSegment> segments,
  })?
  onRecordPomodoroSession;
  final void Function(int addMinutes, bool completedPomodoro) onStatsUpdated;
  final void Function({int? hour, String? prefillText, String? prefillGoalId})
  onOpenCheckin;
  final VoidCallback onTestReminder;
  final VoidCallback? onOpenFocusRooms;
  final VoidCallback? onOpenHealthCoach;
  final VoidCallback? onOpenWatchMode;
  final VoidCallback? onOpenSummary;
  final VoidCallback? onOpenShop;
  final VoidCallback? onOpenZen;
  final ValueChanged<bool>? onCinemaModeChanged;
  final int autoStartPomodoroSignal;
  final VoidCallback? onMinimizeTimer;
  final void Function({
    required bool running,
    required int remainingSec,
    required String phaseLabel,
    required String taskLabel,
  })?
  onUpdateFloatingTimer;
  final UpdateInfo? availableUpdate;
  final VoidCallback? onDismissUpdate;

  const HomeScreen({
    super.key,
    required this.timer,
    required this.settings,
    required this.entries,
    required this.goals,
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
    this.onRecordPomodoroSession,
    required this.onStatsUpdated,
    required this.onOpenCheckin,
    required this.onTestReminder,
    this.onOpenFocusRooms,
    this.onOpenHealthCoach,
    this.onOpenWatchMode,
    this.onOpenSummary,
    this.onOpenShop,
    this.onOpenZen,
    this.onCinemaModeChanged,
    this.autoStartPomodoroSignal = 0,
    this.onMinimizeTimer,
    this.onUpdateFloatingTimer,
    this.availableUpdate,
    this.onDismissUpdate,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  PomodoroTimer get _timer => widget.timer;
  PomodoroPhase get _phase => _timer.phase;
  int get _remainingSec => _timer.remainingSec;
  int get _sessionTotalSec => _timer.sessionTotalSec;
  int get _loggedFocusMinutes => _timer.loggedFocusMinutes;
  int? get _endTimeEpochMs => _timer.endTimeEpochMs;
  bool get _running => _timer.running;

  static const String _activePomoKey = 'saaty_active_pomo_v1';

  int _focusDoneInCycle = 0;
  bool _hardMode = false;
  bool _hardModeBroken = false;
  int? _leftAppAtMs;
  bool _startedByFlip = false;
  int _lastHandledAutoStartSignal = 0;
  bool _oledAodMode = false;
  bool _showClockAndBattery = true;
  int? _batteryLevel;
  bool _charging = false;
  int _lastBatteryPollMs = 0;
  String _cycleDateKey = formatDateKey(DateTime.now());
  bool _orientationUnlocked = true;
  static const String _clockBatteryPrefKey = 'saaty_pomo_show_clock_battery';
  final FlipFocusService _flipService = FlipFocusService();
  late final KeepAwakeLease _keepAwakeLease = KeepAwakeLease(
    AppDependencies.current.keepAwake,
  );
  PlatformCapabilities get _caps => AppDependencies.current.capabilities;
  bool get _supportsHardMode => _caps.supportsHardMode;
  bool get _effectiveHardMode => _caps.effectiveHardMode(_hardMode);
  /// A focus session that has started and not finished yet, paused or running.
  bool get _sessionInProgress =>
      _phase == PomodoroPhase.focus &&
      (_running || _remainingSec < _sessionTotalSec);
  late TextEditingController _taskCtrl;

  /// The stretches of the running session already left behind, oldest first.
  /// The subtask on screen is not in here yet: its stretch is still running.
  final List<PomodoroSegment> _closedSegments = [];

  /// The timer's logged focus minutes when the subtask on screen took over.
  int _segmentStartLoggedMinutes = 0;

  void _syncKeepAwake() {
    unawaited(_keepAwakeLease.sync(shouldKeepAwake: _running || _oledAodMode));
  }

  @override
  void initState() {
    _applyOrientation();
    super.initState();
    _loadClockBatteryPref();
    if (_caps.supportsBatteryLevel) {
      _refreshBatteryLevel();
    }
    WidgetsBinding.instance.addObserver(this);
    _timer.resetTo(widget.settings.focusMinutes * 60);
    _hardMode = _caps.effectiveHardMode(widget.settings.hardModeDefault);
    _taskCtrl = TextEditingController(text: widget.currentTask);
    _syncFlipListener();
    unawaited(_restorePomodoroState());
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
      _startPomodoroNow();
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
      final todayKey = formatDateKey(DateTime.now());
      if (todayKey != _cycleDateKey) {
        _cycleDateKey = todayKey;
        setState(() => _focusDoneInCycle = 0);
      }
      if (_effectiveHardMode && _sessionInProgress && _leftAppAtMs != null) {
        final awaySec =
            (DateTime.now().millisecondsSinceEpoch - _leftAppAtMs!) ~/ 1000;
        _leftAppAtMs = null;
        if (awaySec > 5 && !_hardModeBroken) {
          setState(() => _hardModeBroken = true);
          SoundService.warning();
          HapticService.error();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  '⚠️ غادرت التطبيق أثناء الوضع الصارم — تم إلغاء بونص +25% XP لهذه الجلسة.',
                ),
                duration: Duration(seconds: 4),
              ),
            );
          }
        }
      }
      _syncFlipListener();
      unawaited(
        _consumeForegroundTimerAction().then((handled) {
          if (!handled && mounted) {
            _syncWithClock();
          }
        }),
      );
    } else if (state == AppLifecycleState.paused) {
      if (!_running) {
        _flipService.stop();
      }
      if (_effectiveHardMode && _sessionInProgress) {
        final pausedAt = DateTime.now().millisecondsSinceEpoch;
        unawaited(
          HardModeService.isScreenInteractive().then((screenOn) {
            if (screenOn && _effectiveHardMode && _sessionInProgress) {
              _leftAppAtMs = pausedAt;
            }
          }),
        );
      }
      if (_running &&
          _endTimeEpochMs != null &&
          widget.settings.foregroundTimerServiceEnabled) {
        final isFocus = _phase == PomodoroPhase.focus;
        final cleanTask = _taskCtrl.text.trim();
        final fgsTitle = isFocus
            ? (cleanTask.isNotEmpty
                  ? '🍅 تركيز: $cleanTask'
                  : '🍅 جلسة تركيز جارية')
            : '☕ استراحة جارية';
        final fgsBody = isFocus
            ? 'المؤقت يعمل في الخلفية — يمكنك الإيقاف أو الإلغاء من هنا'
            : 'استعد للجلسة القادمة';
        unawaited(
          HardModeService.startForegroundTimer(
            endTimeEpochMs: _endTimeEpochMs!,
            title: fgsTitle,
            body: fgsBody,
            totalSec: _sessionTotalSec,
          ),
        );
      }
      unawaited(_persistPomodoroState());
    }
  }

  Future<bool> _consumeForegroundTimerAction() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final raw = prefs.getString('saaty_fgs_timer_action');
      if (raw == null || raw.trim().isEmpty) return false;
      await prefs.remove('saaty_fgs_timer_action');
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final action = (map['action'] as String?) ?? '';
      final remSec = (map['remainingSec'] as num?)?.toInt() ?? _remainingSec;
      final newEndMs = (map['endTimeMs'] as num?)?.toInt() ?? 0;
      if (!mounted) return true;

      if (action == 'cancel') {
        _timer.stopAt();
        _hardModeBroken = false;
        _leftAppAtMs = null;
        _startedByFlip = false;
        if (_oledAodMode) _setOledAodMode(false);
        unawaited(HardModeService.stopScreenPinning());
        unawaited(NotificationService.instance.cancelPomodoroEnd());
        unawaited(_clearPersistedPomodoro());
        widget.onCinemaModeChanged?.call(false);
        setState(() => _timer.resetTo(_phaseTotalSec()));
        _syncKeepAwake();
        _notifyFloatingTimer();
        return true;
      }

      if (action == 'pause') {
        _timer.stopAt();
        _leftAppAtMs = null;
        if (_oledAodMode) _setOledAodMode(false);
        unawaited(HardModeService.stopScreenPinning());
        unawaited(NotificationService.instance.cancelPomodoroEnd());
        setState(
          () => _timer.setRemaining(
            remSec.clamp(1, _sessionTotalSec > 0 ? _sessionTotalSec : 7200),
          ),
        );
        _syncKeepAwake();
        unawaited(_persistPomodoroState());
        _notifyFloatingTimer();
        return true;
      }

      if (action == 'resume' &&
          newEndMs > DateTime.now().millisecondsSinceEpoch) {
        final computedRem = PomodoroService.computeRemainingSeconds(
          endTimeEpochMs: newEndMs,
          nowEpochMs: DateTime.now().millisecondsSinceEpoch,
        );
        setState(
          () => _timer.restore(
            phase: _timer.phase,
            sessionTotalSec: _timer.sessionTotalSec,
            remainingSec: computedRem,
            loggedFocusMinutes: _timer.loggedFocusMinutes,
            endTimeEpochMs: newEndMs,
          ),
        );
        _syncKeepAwake();
        unawaited(_persistPomodoroState());
        unawaited(
          NotificationService.instance.schedulePomodoroEnd(
            endTime: DateTime.fromMillisecondsSinceEpoch(newEndMs),
            phase: _phase,
            taskTitle: _taskCtrl.text,
            showOngoing: !widget.settings.foregroundTimerServiceEnabled,
            soundKey: widget.settings.notificationSoundKey,
          ),
        );
        _startUiTicker();
        _notifyFloatingTimer();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cinemaMode != widget.cinemaMode) _applyOrientation();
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
      _hardMode = _caps.effectiveHardMode(widget.settings.hardModeDefault);
    }
    if (!_running &&
        _endTimeEpochMs == null &&
        _remainingSec == _sessionTotalSec &&
        oldWidget.settings.focusMinutes != widget.settings.focusMinutes &&
        _phase == PomodoroPhase.focus) {
      _timer.resetTo(widget.settings.focusMinutes * 60);
    }
    if (widget.autoStartPomodoroSignal > _lastHandledAutoStartSignal &&
        !_running) {
      _lastHandledAutoStartSignal = widget.autoStartPomodoroSignal;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_running) {
          _startPomodoroNow();
        }
      });
    }
  }

  void _notifyFloatingTimer() {
    final g = _selectedGoal;
    final m = _selectedMilestone;
    final task = _taskCtrl.text.trim();
    final taskLabel = m != null
        ? '${g?.title ?? ''} • ${m.text}'
        : (g?.title ?? (task.isNotEmpty ? task : 'جلسة تركيز'));
    widget.onUpdateFloatingTimer?.call(
      running: _running,
      remainingSec: _remainingSec,
      phaseLabel: PomodoroService.phaseLabelArabic(_phase),
      taskLabel: taskLabel,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flipService.stop();
    if (_effectiveHardMode && _running) {
      unawaited(HardModeService.stopScreenPinning());
    }
    unawaited(_keepAwakeLease.release());
    if (_running) {
      unawaited(HardModeService.stopForegroundTimer());
    }
    _timer.stopTicker();
    _taskCtrl.dispose();
    super.dispose();
  }

  int _phaseTotalSec() => PomodoroService.durationSeconds(
    _phase,
    focusMinutes: widget.settings.focusMinutes,
    shortBreakMinutes: widget.settings.shortBreakMinutes,
    longBreakMinutes: widget.settings.longBreakMinutes,
  );

  Future<void> _persistPomodoroState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isPausedMidSession =
          !_running && _remainingSec > 0 && _remainingSec < _sessionTotalSec;
      if (!_running && _endTimeEpochMs == null && !isPausedMidSession) {
        await prefs.remove(_activePomoKey);
        return;
      }
      await prefs.setString(
        _activePomoKey,
        jsonEncode({
          'running': _running,
          'endTimeEpochMs': _endTimeEpochMs,
          'remainingSec': _remainingSec,
          'sessionTotalSec': _sessionTotalSec,
          'loggedFocusMinutes': _loggedFocusMinutes,
          'phaseIndex': _phase.index,
          'focusDoneInCycle': _focusDoneInCycle,
          'cycleDate': _cycleDateKey,
          'hardMode': _effectiveHardMode,
          'hardModeBroken': _hardModeBroken,
          'segments': _closedSegments.map((s) => s.toJson()).toList(),
          'segmentStartLoggedMinutes': _segmentStartLoggedMinutes,
        }),
      );
    } catch (_) {
      // Ignore persistence errors; in-memory timer still works.
    }
  }

  Future<void> _clearPersistedPomodoro() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_activePomoKey);
    } catch (_) {}
  }

  Future<void> _restorePomodoroState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_activePomoKey);
      if (raw == null) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final wasRunning = map['running'] == true;
      final savedEndMs = (map['endTimeEpochMs'] as num?)?.toInt();
      final savedRemSec = (map['remainingSec'] as num?)?.toInt() ?? 0;
      final restoredTotal =
          (map['sessionTotalSec'] as num?)?.toInt() ?? _phaseTotalSec();
      final isPausedSaved =
          !wasRunning && savedRemSec > 0 && savedRemSec < restoredTotal;
      if ((!wasRunning || savedEndMs == null) && !isPausedSaved) return;

      final phaseIdx = (map['phaseIndex'] as num?)?.toInt() ?? 0;
      final restoredPhase = PomodoroPhase
          .values[phaseIdx.clamp(0, PomodoroPhase.values.length - 1)];
      final savedCycleDate = map['cycleDate'] as String?;
      final restoredCycle = savedCycleDate == formatDateKey(DateTime.now())
          ? (map['focusDoneInCycle'] as num?)?.toInt() ?? 0
          : 0;
      final restoredLogged = (map['loggedFocusMinutes'] as num?)?.toInt() ?? 0;
      final restoredHardMode = map['hardMode'] == true;
      final restoredHardBroken = map['hardModeBroken'] == true;
      final restoredSegments = decodePomodoroSegments(map['segments']);
      final restoredSegmentStart =
          (map['segmentStartLoggedMinutes'] as num?)?.toInt() ?? 0;

      if (!mounted) return;
      final resumed = wasRunning && savedEndMs != null;
      setState(() {
        _focusDoneInCycle = restoredCycle;
        _hardMode = _caps.effectiveHardMode(restoredHardMode);
        _hardModeBroken = restoredHardBroken;
        _closedSegments
          ..clear()
          ..addAll(restoredSegments);
        _segmentStartLoggedMinutes = restoredSegmentStart.clamp(
          0,
          restoredLogged,
        );
        _timer.restore(
          phase: restoredPhase,
          sessionTotalSec: restoredTotal,
          remainingSec:
              resumed ? savedRemSec : savedRemSec.clamp(1, restoredTotal),
          loggedFocusMinutes: restoredLogged,
          endTimeEpochMs: resumed ? savedEndMs : null,
        );
      });
      if (wasRunning && savedEndMs != null) {
        widget.onCinemaModeChanged?.call(true);
        _syncKeepAwake();
        _notifyFloatingTimer();
        _startUiTicker();
        _syncWithClock();
      } else {
        _syncKeepAwake();
        _notifyFloatingTimer();
      }
    } catch (_) {
      // Ignore malformed state.
    } finally {
      if (mounted &&
          !_running &&
          widget.autoStartPomodoroSignal > _lastHandledAutoStartSignal) {
        _lastHandledAutoStartSignal = widget.autoStartPomodoroSignal;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_running) {
            _startPomodoroNow();
          }
        });
      }
    }
  }

  void _startUiTicker() {
    _timer.startTicker(_syncWithClock);
  }

  void _syncWithClock() {
    if (!mounted) return;
    _maybePollBattery();
    if (!_running || _endTimeEpochMs == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final newRemaining = PomodoroService.computeRemainingSeconds(
      endTimeEpochMs: _endTimeEpochMs!,
      nowEpochMs: nowMs,
    );

    if (_phase == PomodoroPhase.focus) {
      final deltaMin = _timer.creditFocusMinutes(newRemaining);
      if (deltaMin > 0) {
        widget.onStatsUpdated(deltaMin, false);
      }
    }

    if (newRemaining <= 0) {
      _completeCurrentPhase();
    } else if (newRemaining != _remainingSec) {
      if (newRemaining >= 1 && newRemaining <= 3) {
        SoundService.pomodoroTick();
      }
      setState(() => _timer.setRemaining(newRemaining));
      _notifyFloatingTimer();
    }
  }

  /// Minutes this session has logged on the subtask that is on screen now.
  int get _activeSegmentMinutes {
    final spent = _loggedFocusMinutes - _segmentStartLoggedMinutes;
    return spent < 0 ? 0 : spent;
  }

  /// Banks the minutes spent on the subtask on screen so the next stretch is
  /// counted from now on, against whatever subtask comes next.
  void _closeActiveSegment() {
    final minutes = _activeSegmentMinutes;
    if (minutes > 0) {
      _closedSegments.add(
        PomodoroSegment(
          goalId: widget.currentGoalId,
          milestoneId: widget.currentMilestoneId,
          minutes: minutes,
        ),
      );
    }
    _segmentStartLoggedMinutes = _loggedFocusMinutes;
  }

  /// Every stretch of the running session, the one on screen included.
  List<PomodoroSegment> _sessionSegments() {
    final segments = <PomodoroSegment>[..._closedSegments];
    final minutes = _activeSegmentMinutes;
    if (minutes > 0) {
      segments.add(
        PomodoroSegment(
          goalId: widget.currentGoalId,
          milestoneId: widget.currentMilestoneId,
          minutes: minutes,
        ),
      );
    }
    return segments;
  }

  void _resetSegments() {
    _closedSegments.clear();
    _segmentStartLoggedMinutes = 0;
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
    _closeActiveSegment();
    if (mounted) setState(() {});
    await _openGoalMilestonePicker(context);
  }

  Goal? get _selectedGoal {
    final id = widget.currentGoalId;
    if (id == null) return null;
    for (final g in widget.goals) {
      if (g.id == id) return g;
    }
    return null;
  }

  GoalMilestone? get _selectedMilestone {
    final g = _selectedGoal;
    final mid = widget.currentMilestoneId;
    if (g == null || mid == null) return null;
    for (final m in g.milestones) {
      if (m.id == mid) return m;
    }
    return null;
  }

  Future<void> _completeCurrentPhase() async {
    // Read the split before the timer rolls over to the next phase: advancing
    // resets the logged focus minutes it is measured against.
    final splitSegments = _sessionSegments();
    _resetSegments();
    _timer.stopAt();
    final effectiveHardMode = _effectiveHardMode && !_hardModeBroken;
    _hardModeBroken = false;
    _leftAppAtMs = null;
    _startedByFlip = false;
    if (_oledAodMode) _setOledAodMode(false);
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(_clearPersistedPomodoro());
    unawaited(NotificationService.instance.cancelPomodoroEnd());

    final finished = _phase;
    final completedMinutes = (_sessionTotalSec / 60).round().clamp(1, 360);
    final activeGoal = _selectedGoal;
    final activeMilestone = _selectedMilestone;
    final activeTaskText = _taskCtrl.text.trim();

    final completedRoundIndex = _focusDoneInCycle + 1;
    final totalRounds = widget.settings.pomodoroRounds;
    final next = PomodoroService.advance(
      finished: finished,
      focusDoneInCycle: _focusDoneInCycle,
      roundsPerCycle: totalRounds,
    );
    setState(() {
      _focusDoneInCycle = next.focusDoneInCycle;
      _timer.advanceTo(
        next.phase,
        PomodoroService.durationSeconds(
          next.phase,
          focusMinutes: widget.settings.focusMinutes,
          shortBreakMinutes: widget.settings.shortBreakMinutes,
          longBreakMinutes: widget.settings.longBreakMinutes,
        ),
      );
    });
    _syncKeepAwake();
    _notifyFloatingTimer();
    widget.onCinemaModeChanged?.call(false);

    if (finished == PomodoroPhase.focus) {
      HapticService.success();
      int xpEarned = 25;
      if (widget.onRecordPomodoroSession != null) {
        xpEarned = await widget.onRecordPomodoroSession!(
          durationMinutes: completedMinutes,
          goalId: activeGoal?.id,
          milestoneId: activeMilestone?.id,
          taskText: activeTaskText.isNotEmpty
              ? activeTaskText
              : (activeGoal?.title ?? ''),
          isManual: false,
          hardMode: effectiveHardMode,
          alreadyCountedMinutesInTodayStats: true,
          segments: splitSegments,
        );
      } else {
        widget.onStatsUpdated(0, true);
      }
      if (!mounted) return;
      final nextLabel = PomodoroService.phaseLabelArabic(next.phase);
      final updatedGoalMin = activeGoal != null
          ? activeGoal.totalLoggedMinutes + completedMinutes
          : null;
      final updatedMsMin = activeMilestone != null
          ? activeMilestone.spentMinutes + completedMinutes
          : null;

      final res = await SaatyCutsceneOverlay.showPomodoroVictory(
        context,
        durationMinutes: completedMinutes,
        xpEarned: xpEarned,
        nextPhaseLabel: nextLabel,
        cycleCompleted: next.cycleCompleted,
        roundIndex: completedRoundIndex.clamp(1, totalRounds),
        totalRounds: totalRounds,
        goalTitle: activeGoal?.title,
        goalTotalMinutes: updatedGoalMin,
        milestoneText: activeMilestone?.text,
        milestoneCanComplete: activeMilestone != null && !activeMilestone.done,
        hardMode: effectiveHardMode,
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
        final summaryText = activeTaskText.isNotEmpty
            ? '$activeTaskText ($completedMinutes دقيقة)'
            : 'جلسة تركيز لمدة $completedMinutes دقيقة';
        widget.onOpenCheckin(
          hour: slotStartForHourOfTimestamp(
            DateTime.now()
                .subtract(Duration(minutes: completedMinutes))
                .hour,
            widget.settings.startHour,
            widget.settings.checkinIntervalHours,
          ),
          prefillText: summaryText,
          prefillGoalId: activeGoal?.id,
        );
      }
    } else {
      HapticService.success();
      SoundService.breakEnd();
      if (!mounted) return;
      final nextRound = (_focusDoneInCycle + 1).clamp(1, totalRounds);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'انتهت الراحة — جاهز للجولة $nextRound من $totalRounds؟ 🔔',
          ),
        ),
      );
    }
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
      onRecordPomodoroSession: widget.onRecordPomodoroSession,
      onStatsUpdated: widget.onStatsUpdated,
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
      if (confirm != true) return;
      _hardModeBroken = true;
    }
    _toggleStartPause();
  }

  void _toggleStartPause() {
    HapticService.medium();
    if (_running) {
      SoundService.focusPause();
      _timer.pauseAt(DateTime.now().millisecondsSinceEpoch);
      _leftAppAtMs = null;
      if (_oledAodMode) _setOledAodMode(false);
      unawaited(HardModeService.stopScreenPinning());
      unawaited(HardModeService.stopForegroundTimer());
      unawaited(NotificationService.instance.cancelPomodoroEnd());
      setState(() {});
      _syncKeepAwake();
      unawaited(_persistPomodoroState());
      _notifyFloatingTimer();
      return;
    }

    if (_phase == PomodoroPhase.focus) {
      SoundService.focusStart();
    } else {
      SoundService.breakStart();
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    setState(() {
      _hardModeBroken = false;
      _leftAppAtMs = null;
      _timer.prepare(_phaseTotalSec());
      _timer.startAt(nowMs);
    });
    final endMs = _endTimeEpochMs!;
    _syncKeepAwake();
    _notifyFloatingTimer();
    widget.onCinemaModeChanged?.call(true);
    if (_effectiveHardMode && _phase == PomodoroPhase.focus) {
      unawaited(HardModeService.startScreenPinning());
    }
    unawaited(_persistPomodoroState());
    final useFgs = widget.settings.foregroundTimerServiceEnabled;
    if (useFgs) {
      final isFocus = _phase == PomodoroPhase.focus;
      final cleanTask = _taskCtrl.text.trim();
      final fgsTitle = isFocus
          ? (cleanTask.isNotEmpty
                ? '🍅 تركيز: $cleanTask'
                : '🍅 جلسة تركيز جارية')
          : '☕ استراحة جارية';
      final fgsBody = isFocus
          ? 'المؤقت يعمل في الخلفية — افتح ساعتي للمتابعة'
          : 'استعد للجلسة القادمة';
      unawaited(
        HardModeService.startForegroundTimer(
          endTimeEpochMs: endMs,
          title: fgsTitle,
          body: fgsBody,
          totalSec: _sessionTotalSec,
        ),
      );
    }
    unawaited(
      NotificationService.instance.schedulePomodoroEnd(
        endTime: DateTime.fromMillisecondsSinceEpoch(endMs),
        phase: _phase,
        taskTitle: _taskCtrl.text,
        showOngoing: !useFgs,
      ),
    );
    _startUiTicker();
  }

  Future<void> _resetTimer() async {
    final hasProgress =
        _running || _remainingSec < _sessionTotalSec || _loggedFocusMinutes > 0;
    if (hasProgress && mounted) {
      HapticService.error();
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: const Text('إلغاء جلسة البومودورو؟'),
          content: const Text(
            'لو ألغيت الجلسة الآن، هيضيع تقدمك في هذه الجلسة ولن يتم حفظها أو احتساب الـ XP لها.',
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
    _timer.stopAt();
    _resetSegments();
    _hardModeBroken = false;
    _leftAppAtMs = null;
    _startedByFlip = false;
    if (_oledAodMode) _setOledAodMode(false);
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(NotificationService.instance.cancelPomodoroEnd());
    unawaited(_clearPersistedPomodoro());
    widget.onCinemaModeChanged?.call(false);
    setState(() => _timer.resetTo(_phaseTotalSec()));
    _syncKeepAwake();
    _notifyFloatingTimer();
  }

  /// One-tap start: begins a focus Pomodoro session right away.
  void _startPomodoroNow() {
    _resetSegments();
    setState(() {
      _timer.advanceTo(
        PomodoroPhase.focus,
        widget.settings.focusMinutes * 60,
      );
    });
    _toggleStartPause();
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

  Future<void> _toggleClockAndBattery() async {
    final next = !_showClockAndBattery;
    setState(() => _showClockAndBattery = next);
    if (next) _refreshBatteryLevel();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_clockBatteryPrefKey, next);
    } catch (_) {}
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
    setState(() => _oledAodMode = enabled);
    _applyOrientation();
    // AMOLED mode hides the Android navigation bar as well as the status bar.
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        enabled ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      ),
    );
    _syncKeepAwake();
  }

  /// Portrait everywhere except the full-screen focus views, where the layout
  /// is designed to fill whatever orientation the phone is in.
  void _applyOrientation() {
    final unlocked = _oledAodMode || widget.cinemaMode;
    if (unlocked == _orientationUnlocked) return;
    _orientationUnlocked = unlocked;
    unawaited(
      SystemChrome.setPreferredOrientations(
        unlocked
            ? const [
                DeviceOrientation.portraitUp,
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : const [DeviceOrientation.portraitUp],
      ),
    );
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
      taskText: _oledTaskText(),
      onExit: () => _setOledAodMode(false),
    );
  }

  /// Full-screen, calm focus view shown while a focus session runs.
  Widget _buildCinemaView(BuildContext context) {
    return HomeCinemaView(
      remainingSec: _remainingSec,
      phase: _phase,
      running: _running,
      effectiveHardMode: _effectiveHardMode,
      hardModeBroken: _hardModeBroken,
      oledAodMode: _oledAodMode,
      focusDoneInCycle: _focusDoneInCycle,
      phaseTotalSec: _phaseTotalSec(),
      taskText: _taskCtrl.text.trim(),
      selectedGoal: _selectedGoal,
      selectedMilestone: _selectedMilestone,
      settings: widget.settings,
      showClockAndBattery: _showClockAndBattery,
      doubleTapToAmoled: widget.settings.doubleTapToAmoled,
      caps: _caps,
      clockPill: _buildClockBatteryPill(),
      aodView: _buildOledAodView(context),
      onToggleClockAndBattery: _toggleClockAndBattery,
      onSetOledAodMode: _setOledAodMode,
      onNotifyFloatingTimer: _notifyFloatingTimer,
      onRequestStopOrPause: _requestStopOrPause,
      onOpenGoalMilestonePicker: () => _openGoalMilestonePicker(context),
      canSplitSession: _sessionInProgress && _phase == PomodoroPhase.focus,
      segmentMinutes: _activeSegmentMinutes,
      onSwitchSubtask: () => _switchSubtask(context),
      onCompleteSubtaskAndSwitch: () =>
          _switchSubtask(context, markDone: true),
      onReset: _resetTimer,
      onCancelSession: _resetTimer,
      onSaveSession: _saveSessionToJournal,
      onMinimizeTimer: widget.onMinimizeTimer,
    );
  }

  void _saveSessionToJournal() {
    HapticService.tap();
    final workedMin = ((_phaseTotalSec() - _remainingSec) ~/ 60).clamp(
      1,
      widget.settings.focusMinutes,
    );
    final task = _taskCtrl.text.trim();
    final text = task.isNotEmpty
        ? '$task ($workedMin دقيقة)'
        : 'جلسة تركيز لمدة $workedMin دقيقة';
    widget.onOpenCheckin(
      hour: slotStartForHourOfTimestamp(
        DateTime.now().subtract(Duration(minutes: workedMin)).hour,
        widget.settings.startHour,
        widget.settings.checkinIntervalHours,
      ),
      prefillText: text,
      prefillGoalId: widget.currentGoalId,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cinemaMode) return _buildCinemaView(context);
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
          update: update,
          onDismissUpdate: () => widget.onDismissUpdate?.call(),
          mascotAsset: mascotAsset,
          loggedSlots: loggedSlots,
          moodText: moodText,
          moodColor: moodColor,
          progress: progress,
          totalSlots: totalSlots,
        ),
        const SizedBox(height: 12),

        // 2) Hero card for the current period
        HomeCurrentPeriodCard(
          settings: widget.settings,
          caps: _caps,
          hardMode: _hardMode,
          supportsHardMode: _supportsHardMode,
          selectedGoal: _selectedGoal,
          selectedMilestone: _selectedMilestone,
          taskController: _taskCtrl,
          onTaskChanged: widget.onTaskChanged,
          onOpenCheckin: widget.onOpenCheckin,
          onOpenGoalMilestonePicker: () => _openGoalMilestonePicker(context),
          onOpenManualPomodoroSheet: () => _openManualPomodoroSheet(context),
          onStartPomodoro: _startPomodoroNow,
          onHardModeChanged: (v) => setState(() => _hardMode = v),
          currentSlot: currentSlot,
          currentSpan: currentSpan,
          minutesLeftInSlot: slotMinutesLeft,
          currentEntry: currentEntry,
        ),
        if (widget.settings.journalEnabled) ...[
          const SizedBox(height: 16),

          HomePeriodSlotsList(
            settings: widget.settings,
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
