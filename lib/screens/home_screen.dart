import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:ui' show FontFeature;
import '../models/app_models.dart';
import '../platform/platform.dart';
import '../services/flip_focus_service.dart';
import '../services/hard_mode_service.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import '../services/notification_service.dart';
import '../services/pomodoro_service.dart';
import '../services/update_check_service.dart';
import '../widgets/clock_pill.dart';
import '../widgets/pomodoro_complete_dialog.dart';
import '../widgets/saaty_cutscene_overlay.dart';
import '../widgets/saaty_lottie.dart';

class HomeScreen extends StatefulWidget {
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
  static const String _activePomoKey = 'saaty_active_pomo_v1';

  PomodoroPhase _phase = PomodoroPhase.focus;
  int _focusDoneInCycle = 0;
  int _remainingSec = 25 * 60;
  int _sessionTotalSec = 25 * 60;
  int _loggedFocusMinutes = 0;
  int? _endTimeEpochMs;
  bool _running = false;
  bool _hardMode = false;
  bool _hardModeBroken = false;
  int? _leftAppAtMs;
  bool _startedByFlip = false;
  int _lastHandledAutoStartSignal = 0;
  bool _oledAodMode = false;
  bool _showClockAndBattery = true;
  int? _batteryLevel;
  static const String _clockBatteryPrefKey = 'saaty_pomo_show_clock_battery';
  final FlipFocusService _flipService = FlipFocusService();
  late final KeepAwakeLease _keepAwakeLease = KeepAwakeLease(
    AppDependencies.current.keepAwake,
  );
  PlatformCapabilities get _caps => AppDependencies.current.capabilities;
  bool get _supportsHardMode => _caps.supportsHardMode;
  bool get _effectiveHardMode => _caps.effectiveHardMode(_hardMode);
  Timer? _ticker;
  late TextEditingController _taskCtrl;

  void _syncKeepAwake() {
    unawaited(_keepAwakeLease.sync(shouldKeepAwake: _running || _oledAodMode));
  }

  @override
  void initState() {
    super.initState();
    _loadClockBatteryPref();
    if (_caps.supportsBatteryLevel) {
      _refreshBatteryLevel();
    }
    WidgetsBinding.instance.addObserver(this);
    _remainingSec = widget.settings.focusMinutes * 60;
    _sessionTotalSec = _remainingSec;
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
      if (_running &&
          _effectiveHardMode &&
          _phase == PomodoroPhase.focus &&
          _leftAppAtMs != null) {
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
      if (_running && _effectiveHardMode && _phase == PomodoroPhase.focus) {
        final pausedAt = DateTime.now().millisecondsSinceEpoch;
        unawaited(
          HardModeService.isScreenInteractive().then((screenOn) {
            if (screenOn &&
                _running &&
                _effectiveHardMode &&
                _phase == PomodoroPhase.focus) {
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
        _ticker?.cancel();
        _endTimeEpochMs = null;
        _hardModeBroken = false;
        _leftAppAtMs = null;
        _startedByFlip = false;
        if (_oledAodMode) _setOledAodMode(false);
        unawaited(HardModeService.stopScreenPinning());
        unawaited(NotificationService.instance.cancelPomodoroEnd());
        unawaited(_clearPersistedPomodoro());
        widget.onCinemaModeChanged?.call(false);
        setState(() {
          _running = false;
          _loggedFocusMinutes = 0;
          _remainingSec = _phaseTotalSec();
          _sessionTotalSec = _remainingSec;
        });
        _syncKeepAwake();
        _notifyFloatingTimer();
        return true;
      }

      if (action == 'pause') {
        _ticker?.cancel();
        _endTimeEpochMs = null;
        _leftAppAtMs = null;
        if (_oledAodMode) _setOledAodMode(false);
        unawaited(HardModeService.stopScreenPinning());
        unawaited(NotificationService.instance.cancelPomodoroEnd());
        setState(() {
          _running = false;
          _remainingSec = remSec.clamp(
            1,
            _sessionTotalSec > 0 ? _sessionTotalSec : 7200,
          );
        });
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
        setState(() {
          _running = true;
          _endTimeEpochMs = newEndMs;
          _remainingSec = computedRem;
        });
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
      _remainingSec = widget.settings.focusMinutes * 60;
      _sessionTotalSec = _remainingSec;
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
    _ticker?.cancel();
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
          'hardMode': _effectiveHardMode,
          'hardModeBroken': _hardModeBroken,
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
      final restoredCycle = (map['focusDoneInCycle'] as num?)?.toInt() ?? 0;
      final restoredLogged = (map['loggedFocusMinutes'] as num?)?.toInt() ?? 0;
      final restoredHardMode = map['hardMode'] == true;
      final restoredHardBroken = map['hardModeBroken'] == true;

      if (!mounted) return;
      setState(() {
        _phase = restoredPhase;
        _focusDoneInCycle = restoredCycle;
        _sessionTotalSec = restoredTotal;
        _loggedFocusMinutes = restoredLogged;
        _hardMode = _caps.effectiveHardMode(restoredHardMode);
        _hardModeBroken = restoredHardBroken;
        if (wasRunning && savedEndMs != null) {
          _endTimeEpochMs = savedEndMs;
          _running = true;
        } else {
          _endTimeEpochMs = null;
          _remainingSec = savedRemSec.clamp(1, restoredTotal);
          _running = false;
        }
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
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _syncWithClock();
    });
  }

  void _syncWithClock() {
    if (!mounted || !_running || _endTimeEpochMs == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final newRemaining = PomodoroService.computeRemainingSeconds(
      endTimeEpochMs: _endTimeEpochMs!,
      nowEpochMs: nowMs,
    );

    if (_phase == PomodoroPhase.focus) {
      final deltaMin = PomodoroService.computeNewlyElapsedMinutes(
        totalSec: _sessionTotalSec,
        remainingSec: newRemaining,
        alreadyLoggedMinutes: _loggedFocusMinutes,
      );
      if (deltaMin > 0) {
        _loggedFocusMinutes += deltaMin;
        widget.onStatsUpdated(deltaMin, false);
      }
    }

    if (newRemaining <= 0) {
      _completeCurrentPhase();
    } else if (newRemaining != _remainingSec) {
      if (newRemaining >= 1 && newRemaining <= 3) {
        SoundService.pomodoroTick();
      }
      setState(() => _remainingSec = newRemaining);
      _notifyFloatingTimer();
    }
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
    _ticker?.cancel();
    _endTimeEpochMs = null;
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
      _running = false;
      _phase = next.phase;
      _focusDoneInCycle = next.focusDoneInCycle;
      _loggedFocusMinutes = 0;
      _remainingSec = _phaseTotalSec();
      _sessionTotalSec = _remainingSec;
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
          hour: slotStartForHour(
            DateTime.now().hour,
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

  Future<void> _openGoalMilestonePicker(BuildContext context) async {
    HapticService.tap();
    String? tempGoalId = widget.currentGoalId;
    String? tempMsId = widget.currentMilestoneId;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          final cs = Theme.of(sheetCtx).colorScheme;
          Goal? selected;
          for (final g in widget.goals) {
            if (g.id == tempGoalId) {
              selected = g;
              break;
            }
          }
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'اختر المهمة والخطوة الفرعية',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (widget.goals.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'لا توجد أهداف بعد — أضف هدفاً من تبويب الأهداف لربط وقت التركيز به.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    else ...[
                      DropdownButtonFormField<String?>(
                        value: selected?.id,
                        decoration: const InputDecoration(
                          labelText: 'الهدف / المهمة الرئيسية',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.flag_rounded),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('بدون هدف محدد'),
                          ),
                          ...widget.goals.map(
                            (g) => DropdownMenuItem<String?>(
                              value: g.id,
                              child: Text(
                                '${g.title} (${formatDurationMinutesArabic(g.totalLoggedMinutes)})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          HapticService.select();
                          setSheet(() {
                            tempGoalId = v;
                            tempMsId = null;
                          });
                        },
                      ),
                      if (selected != null &&
                          selected.milestones.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'الخطوة الفرعية (Subtask)',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              label: const Text('الهدف بالكامل'),
                              selected: tempMsId == null,
                              onSelected: (_) {
                                HapticService.select();
                                setSheet(() => tempMsId = null);
                              },
                            ),
                            ...selected.milestones.map(
                              (m) => ChoiceChip(
                                label: Text(
                                  m.spentMinutes > 0
                                      ? '${m.text} (${formatDurationMinutesArabic(m.spentMinutes)})'
                                      : m.text,
                                ),
                                selected: tempMsId == m.id,
                                avatar: m.done
                                    ? Icon(
                                        Icons.check_circle,
                                        size: 16,
                                        color: cs.primary,
                                      )
                                    : null,
                                onSelected: (_) {
                                  HapticService.select();
                                  setSheet(() => tempMsId = m.id);
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        HapticService.medium();
                        widget.onGoalChanged(tempGoalId);
                        widget.onMilestoneChanged?.call(tempMsId);
                        if (selected != null) {
                          _taskCtrl.text = selected.title;
                          widget.onTaskChanged(selected.title);
                        }
                        Navigator.of(sheetCtx).pop();
                      },
                      child: const Text('تأكيد الاختيار'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openManualPomodoroSheet(BuildContext context) async {
    HapticService.tap();
    int durationMin = widget.settings.focusMinutes;
    final customCtrl = TextEditingController(text: '$durationMin');
    final noteCtrl = TextEditingController(text: _taskCtrl.text.trim());
    String? goalId = widget.currentGoalId;
    String? milestoneId = widget.currentMilestoneId;
    String dateKey = formatDateKey(DateTime.now());

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          Goal? selectedGoal;
          for (final g in widget.goals) {
            if (g.id == goalId) {
              selectedGoal = g;
              break;
            }
          }
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'إضافة جلسة بومودورو / مذاكرة يدوياً',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'مدة الجلسة (بالدقائق)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [15, 25, 45, 60, 90].map((m) {
                        return ChoiceChip(
                          label: Text('$m د'),
                          selected: durationMin == m,
                          onSelected: (_) {
                            HapticService.select();
                            setSheet(() {
                              durationMin = m;
                              customCtrl.text = '$m';
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: customCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'أو أدخل مدة مخصصة (دقيقة)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) {
                        final parsed = int.tryParse(v.trim());
                        if (parsed != null && parsed > 0) {
                          setSheet(() => durationMin = parsed.clamp(1, 360));
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    if (widget.goals.isNotEmpty) ...[
                      DropdownButtonFormField<String?>(
                        value: selectedGoal?.id,
                        decoration: const InputDecoration(
                          labelText: 'الهدف / المهمة (اختياري)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('بدون هدف محدد'),
                          ),
                          ...widget.goals.map(
                            (g) => DropdownMenuItem<String?>(
                              value: g.id,
                              child: Text(
                                g.title,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          HapticService.select();
                          setSheet(() {
                            goalId = v;
                            milestoneId = null;
                          });
                        },
                      ),
                      if (selectedGoal != null &&
                          selectedGoal.milestones.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String?>(
                          value:
                              selectedGoal.milestones.any(
                                (m) => m.id == milestoneId,
                              )
                              ? milestoneId
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'الخطوة الفرعية (اختياري)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('الهدف بالكامل'),
                            ),
                            ...selectedGoal.milestones.map(
                              (m) => DropdownMenuItem<String?>(
                                value: m.id,
                                child: Text(
                                  m.text,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            HapticService.select();
                            setSheet(() => milestoneId = v);
                          },
                        ),
                      ],
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'ماذا ذاكرت أو أنجزت؟ (اختياري)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final initDt =
                            DateTime.tryParse(dateKey) ?? DateTime.now();
                        final picked = await showDatePicker(
                          context: sheetCtx,
                          initialDate: initDt,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setSheet(() => dateKey = formatDateKey(picked));
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'تاريخ الجلسة',
                          border: OutlineInputBorder(),
                          isDense: true,
                          prefixIcon: Icon(
                            Icons.calendar_today_outlined,
                            size: 18,
                          ),
                        ),
                        child: Text(dateKey),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () async {
                        final mins =
                            (int.tryParse(customCtrl.text.trim()) ??
                                    durationMin)
                                .clamp(1, 360);
                        HapticService.success();
                        if (widget.onRecordPomodoroSession != null) {
                          await widget.onRecordPomodoroSession!(
                            durationMinutes: mins,
                            goalId: goalId,
                            milestoneId: milestoneId,
                            taskText: noteCtrl.text.trim(),
                            dateKey: dateKey,
                            isManual: true,
                            hardMode: false,
                            alreadyCountedMinutesInTodayStats: false,
                          );
                        } else {
                          widget.onStatsUpdated(mins, true);
                        }
                        if (!sheetCtx.mounted) return;
                        Navigator.of(sheetCtx).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'تمت إضافة جلسة $mins دقيقة للسجل (جلسة يدوية • بدون XP) ✓',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('حفظ الجلسة'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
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
      if (_endTimeEpochMs != null) {
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        _remainingSec = PomodoroService.computeRemainingSeconds(
          endTimeEpochMs: _endTimeEpochMs!,
          nowEpochMs: nowMs,
        );
      }
      _ticker?.cancel();
      _endTimeEpochMs = null;
      _leftAppAtMs = null;
      if (_oledAodMode) _setOledAodMode(false);
      unawaited(HardModeService.stopScreenPinning());
      unawaited(HardModeService.stopForegroundTimer());
      unawaited(NotificationService.instance.cancelPomodoroEnd());
      setState(() => _running = false);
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
    final endMs = nowMs + (_remainingSec * 1000);
    setState(() {
      _running = true;
      _hardModeBroken = false;
      _leftAppAtMs = null;
      _endTimeEpochMs = endMs;
      if (_sessionTotalSec < _remainingSec) {
        _sessionTotalSec = _phaseTotalSec();
      }
    });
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
    _ticker?.cancel();
    _endTimeEpochMs = null;
    _hardModeBroken = false;
    _leftAppAtMs = null;
    _startedByFlip = false;
    if (_oledAodMode) _setOledAodMode(false);
    unawaited(HardModeService.stopScreenPinning());
    unawaited(HardModeService.stopForegroundTimer());
    unawaited(NotificationService.instance.cancelPomodoroEnd());
    unawaited(_clearPersistedPomodoro());
    widget.onCinemaModeChanged?.call(false);
    setState(() {
      _running = false;
      _loggedFocusMinutes = 0;
      _remainingSec = _phaseTotalSec();
      _sessionTotalSec = _remainingSec;
    });
    _syncKeepAwake();
    _notifyFloatingTimer();
  }

  /// One-tap start: begins a focus Pomodoro session right away.
  void _startPomodoroNow() {
    _ticker?.cancel();
    _endTimeEpochMs = null;
    setState(() {
      _running = false;
      _phase = PomodoroPhase.focus;
      _loggedFocusMinutes = 0;
      _remainingSec = widget.settings.focusMinutes * 60;
      _sessionTotalSec = _remainingSec;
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
    final pct = await HardModeService.getBatteryLevel();
    if (mounted && pct != null) {
      setState(() => _batteryLevel = pct);
    }
  }

  Widget _buildClockBatteryPill() {
    if (!_showClockAndBattery) return const SizedBox.shrink();
    return ClockPill(
      time: DateTime.now(),
      batteryPercent: _caps.supportsBatteryLevel ? _batteryLevel : null,
    );
  }

  void _setOledAodMode(bool enabled) {
    if (_oledAodMode == enabled) return;
    setState(() => _oledAodMode = enabled);
    _syncKeepAwake();
  }

  /// Pure-black AMOLED Always-On Focus Mode with slow minute-based pixel shift
  /// to protect OLED panels from burn-in while keeping the countdown visible.
  Widget _buildOledAodView(BuildContext context) {
    const offsets = <Alignment>[
      Alignment(0.0, -0.18),
      Alignment(0.08, -0.04),
      Alignment(-0.08, 0.08),
      Alignment(0.06, 0.16),
      Alignment(-0.06, -0.10),
    ];
    final shiftIdx = (_remainingSec ~/ 60) % offsets.length;
    final label = PomodoroService.phaseLabelArabic(_phase);
    final goalTitle = _selectedGoal?.title;
    final subTitle = _selectedMilestone?.text;
    final taskText = goalTitle != null
        ? (subTitle != null ? '$goalTitle • $subTitle' : goalTitle)
        : _taskCtrl.text.trim();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _setOledAodMode(false);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () {
          HapticService.tap();
          _setOledAodMode(false);
        },
        child: Container(
          color: Colors.black,
          width: double.infinity,
          height: double.infinity,
          child: SafeArea(
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 1400),
              curve: Curves.easeInOut,
              alignment: offsets[shiftIdx],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: const Color(0xFF14B8A6).withOpacity(0.55),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      PomodoroService.formatClock(_remainingSec),
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.62),
                        fontSize: 72,
                        fontWeight: FontWeight.w300,
                        letterSpacing: 3,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (taskText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        taskText,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.38),
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    if (_effectiveHardMode &&
                        _phase == PomodoroPhase.focus) ...[
                      const SizedBox(height: 10),
                      Icon(
                        Icons.lock_rounded,
                        size: 16,
                        color: Colors.white.withOpacity(0.28),
                      ),
                    ],
                    const SizedBox(height: 28),
                    Text(
                      'اضغط مرتين للخروج من وضع OLED',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.22),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Full-screen, calm focus view shown while a focus session runs.
  Widget _buildCinemaView(BuildContext context) {
    if (_oledAodMode) return _buildOledAodView(context);
    const teal = Color(0xFF14B8A6);
    final total = _phaseTotalSec();
    final progress = total > 0 ? (_remainingSec / total).clamp(0.0, 1.0) : 0.0;
    final label = PomodoroService.phaseLabelArabic(_phase);
    final task = _taskCtrl.text.trim();
    return PopScope(
      canPop:
          !(_effectiveHardMode && _running && _phase == PomodoroPhase.focus),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _effectiveHardMode && _running) {
          SoundService.warning();
          HapticService.error();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '🔒 الوضع الصارم مفعّل — لا يمكنك الخروج قبل انتهاء الجلسة',
              ),
              duration: Duration(seconds: 2),
            ),
          );
        }
      },
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0B1120), Color(0xFF13223D), Color(0xFF0B1120)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: teal.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: teal.withOpacity(0.4)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.timer_rounded,
                                color: teal,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_effectiveHardMode &&
                            _phase == PomodoroPhase.focus) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (_hardModeBroken
                                          ? Colors.amber
                                          : const Color(0xFFEF4444))
                                      .withOpacity(0.2),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color:
                                    (_hardModeBroken
                                            ? Colors.amber
                                            : const Color(0xFFEF4444))
                                        .withOpacity(0.6),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _hardModeBroken
                                      ? Icons.warning_amber_rounded
                                      : Icons.lock_rounded,
                                  color: _hardModeBroken
                                      ? Colors.amber
                                      : const Color(0xFFFCA5A5),
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _hardModeBroken ? 'تم كسر القفل' : 'صارم 🔒',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else if (_effectiveHardMode &&
                            _phase != PomodoroPhase.focus) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withOpacity(0.22),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: const Color(0xFF34D399).withOpacity(0.6),
                              ),
                            ),
                            child: const Text(
                              'الوضع الصارم مفكوك في الراحة 🔓',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                        const Spacer(),
                        IconButton(
                          tooltip: _caps.supportsBatteryLevel
                              ? (_showClockAndBattery
                                    ? 'إخفاء الساعة ونسبة البطارية'
                                    : 'إظهار الساعة ونسبة البطارية')
                              : (_showClockAndBattery
                                    ? 'إخفاء الساعة'
                                    : 'إظهار الساعة'),
                          onPressed: () {
                            HapticService.tap();
                            _toggleClockAndBattery();
                          },
                          icon: Icon(
                            _caps.supportsBatteryLevel
                                ? (_showClockAndBattery
                                      ? Icons.battery_std_rounded
                                      : Icons.battery_unknown_rounded)
                                : (_showClockAndBattery
                                      ? Icons.access_time_filled_rounded
                                      : Icons.access_time_rounded),
                            color: _showClockAndBattery
                                ? const Color(0xFF34D399)
                                : Colors.white54,
                            size: 20,
                          ),
                        ),
                        IconButton(
                          tooltip: 'وضع OLED الدائم (شاشة سوداء موفّرة)',
                          onPressed: () {
                            HapticService.tap();
                            _setOledAodMode(true);
                          },
                          icon: const Icon(
                            Icons.nights_stay_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ),
                        if (!(_effectiveHardMode &&
                                _phase == PomodoroPhase.focus) &&
                            widget.onMinimizeTimer != null)
                          IconButton(
                            tooltip: 'تصغير للشريط العائم',
                            onPressed: () {
                              HapticService.tap();
                              _notifyFloatingTimer();
                              widget.onMinimizeTimer!();
                            },
                            icon: const Icon(
                              Icons.picture_in_picture_alt_rounded,
                              color: Colors.white70,
                              size: 20,
                            ),
                          ),
                        TextButton.icon(
                          onPressed: _requestStopOrPause,
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                            size: 18,
                          ),
                          label: const Text(
                            'إنهاء الجلسة',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                    if (_showClockAndBattery) ...[
                      const SizedBox(height: 8),
                      Center(child: _buildClockBatteryPill()),
                    ],
                    const Spacer(),
                    SaatyLottie(
                      assetName: _phase == PomodoroPhase.shortBreak
                          ? 'mascot_coffee.json'
                          : _phase == PomodoroPhase.longBreak
                          ? 'mascot_stretching.json'
                          : (_running
                                ? (_effectiveHardMode
                                      ? 'mascot_strict_guard.json'
                                      : 'mascot_focus_zen.json')
                                : 'mascot_welcome.json'),
                      size: 120,
                      animate: true,
                      interactive: true,
                      accessoryEmoji: widget.settings.mascotAccessory,
                      fallbackIcon: Icons.timer_rounded,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'جولة ${(_focusDoneInCycle + (_phase == PomodoroPhase.focus ? 1 : 0)).clamp(1, widget.settings.pomodoroRounds)} من ${widget.settings.pomodoroRounds}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ...List.generate(widget.settings.pomodoroRounds, (idx) {
                          final done = idx < _focusDoneInCycle;
                          final active =
                              idx == _focusDoneInCycle &&
                              _phase == PomodoroPhase.focus;
                          return Container(
                            width: active ? 16 : 8,
                            height: 8,
                            margin: const EdgeInsets.symmetric(horizontal: 2.5),
                            decoration: BoxDecoration(
                              color: done
                                  ? const Color(0xFFFFC800)
                                  : (active ? teal : Colors.white24),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _selectedGoal?.title ??
                          (task.isEmpty ? 'ركّز على مهمتك الحالية' : task),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _openGoalMilestonePicker(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.22),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.checklist_rounded,
                              color: teal,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _selectedMilestone != null
                                    ? 'الخطوة: ${_selectedMilestone!.text}'
                                    : (_selectedGoal != null
                                          ? 'اختر خطوة فرعية'
                                          : 'ربط بهدف وخطوة فرعية'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: Colors.white70,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: 240,
                      height: 240,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 10,
                            backgroundColor: Colors.white.withOpacity(0.08),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              teal,
                            ),
                          ),
                          Center(
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                _formatSec(_remainingSec),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 56,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton.outlined(
                          onPressed: _resetTimer,
                          icon: const Icon(
                            Icons.refresh,
                            color: Colors.white70,
                          ),
                          tooltip: 'إعادة ضبط',
                          style: IconButton.styleFrom(
                            side: BorderSide(
                              color: Colors.white.withOpacity(0.25),
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        FilledButton.icon(
                          onPressed: _requestStopOrPause,
                          icon: Icon(
                            _running
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          label: Text(_running ? 'إيقاف مؤقت' : 'متابعة'),
                          style: FilledButton.styleFrom(
                            backgroundColor: teal,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 14,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        IconButton.outlined(
                          onPressed: _saveSessionToJournal,
                          icon: const Icon(
                            Icons.bookmark_add_outlined,
                            color: Colors.white70,
                          ),
                          tooltip: 'حفظ في الجورنال',
                          style: IconButton.styleFrom(
                            side: BorderSide(
                              color: Colors.white.withOpacity(0.25),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatSec(int totalSec) {
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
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
      hour: slotStartForHour(
        DateTime.now().hour,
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
                        'اضغط للتحميل من GitHub Releases',
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onPrimaryContainer.withOpacity(0.8),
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
                    final uri = Uri.tryParse(update.releaseUrl);
                    if (uri != null) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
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
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Row(
            children: [
              SaatyLottie(
                assetName: mascotAsset == 'mascot_welcome.json'
                    ? (DateTime.now().hour >= 23 || DateTime.now().hour < 5
                          ? 'mascot_sleeping.json'
                          : (DateTime.now().hour >= 5 &&
                                    DateTime.now().hour < 10
                                ? 'mascot_coffee.json'
                                : (loggedSlots == 0 && DateTime.now().hour >= 16
                                      ? 'mascot_bored.json'
                                      : mascotAsset)))
                    : mascotAsset,
                size: 60,
                animate: true,
                interactive: true,
                accessoryEmoji: widget.settings.mascotAccessory,
                fallbackIcon: Icons.mood_rounded,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      moodText,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: moodColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'تقدّم اليوم: $loggedSlots من $totalSlots فترة',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2) Hero card for the current period
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [cs.primary, cs.primary.withOpacity(0.82)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'الفترة الحالية',
                style: TextStyle(
                  color: cs.onPrimary.withOpacity(0.85),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatSlotRangeArabic(currentSlot, currentSpan),
                      style: TextStyle(
                        color: cs.onPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Icon(
                    currentEntry.isNotEmpty
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    color: cs.onPrimary,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                currentEntry.isNotEmpty
                    ? 'مسجّلة ✓ ${currentEntry.first.text}'
                    : 'لسه متسجّلتش — دقيقة واحدة وتخلص',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: cs.onPrimary.withOpacity(0.9),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'المهمة التي تعمل عليها الآن',
                style: TextStyle(
                  color: cs.onPrimary.withOpacity(0.9),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _taskCtrl,
                onChanged: (v) {
                  HapticService.select();
                  widget.onTaskChanged(v);
                },
                style: TextStyle(color: cs.onPrimary),
                decoration: InputDecoration(
                  hintText: 'اكتب مهمتك الحالية...',
                  hintStyle: TextStyle(
                    color: cs.onPrimary.withOpacity(0.6),
                    fontSize: 13,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.14),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        HapticService.tap();
                        widget.onOpenCheckin(hour: currentSlot);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.onPrimary,
                        foregroundColor: cs.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const Text(
                        'سجّل الآن',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _startPomodoroNow,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: cs.onPrimary,
                        side: BorderSide(color: cs.onPrimary.withOpacity(0.7)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 20),
                      label: const Text(
                        'ابدأ بومودورو',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => _openGoalMilestonePicker(context),
                      style: TextButton.styleFrom(
                        foregroundColor: cs.onPrimary,
                        backgroundColor: Colors.white.withOpacity(0.14),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(Icons.flag_outlined, size: 16),
                      label: Text(
                        _selectedMilestone != null
                            ? '${_selectedGoal!.title} • ${_selectedMilestone!.text}'
                            : (_selectedGoal != null
                                  ? _selectedGoal!.title
                                  : 'اختر هدف/خطوة'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () => _openManualPomodoroSheet(context),
                    style: TextButton.styleFrom(
                      foregroundColor: cs.onPrimary,
                      backgroundColor: Colors.white.withOpacity(0.14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    icon: const Icon(Icons.add_task_rounded, size: 16),
                    label: const Text(
                      'إضافة جلسة يدوياً',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (_supportsHardMode)
                    FilterChip(
                      selected: _hardMode,
                      onSelected: (v) {
                        HapticService.select();
                        SoundService.select();
                        setState(() => _hardMode = v);
                      },
                      avatar: Icon(
                        _hardMode
                            ? Icons.lock_rounded
                            : Icons.lock_open_rounded,
                        size: 15,
                        color: _hardMode ? Colors.white : cs.primary,
                      ),
                      label: Text(
                        _hardMode
                            ? 'الوضع الصارم مفعّل (+25% XP)'
                            : 'الوضع الصارم',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _hardMode ? Colors.white : cs.onSurface,
                        ),
                      ),
                      selectedColor: const Color(0xFFDC2626),
                      backgroundColor: Colors.white.withOpacity(0.9),
                      checkmarkColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    ),
                  if (_caps.supportsFlipToFocus &&
                      widget.settings.flipToFocusEnabled)
                    Chip(
                      avatar: const Icon(
                        Icons.screen_rotation_rounded,
                        size: 15,
                      ),
                      label: const Text(
                        'اقلب الهاتف للتركيز ↻',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      backgroundColor: Colors.white.withOpacity(0.9),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3) Today's periods list
        Text(
          'فترات اليوم',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...displaySlots.map((slot) {
          final slotSpan = (outsideDayRange && slot == currentSlot)
              ? 1
              : interval;
          final entries =
              todayLogs
                  .where((e) => e.hour >= slot && e.hour < slot + slotSpan)
                  .toList()
                ..sort((a, b) => a.hour.compareTo(b.hour));
          final isCurrent =
              now.hour >= slot &&
              now.hour < slot + slotSpan &&
              todayKey == formatDateKey(now);
          return Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isCurrent ? cs.primary : cs.outlineVariant,
                width: isCurrent ? 1.5 : 1,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                HapticService.tap();
                if (entries.isNotEmpty) {
                  widget.onOpenCheckin(hour: entries.first.hour);
                } else {
                  widget.onOpenCheckin(hour: slot);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      entries.isNotEmpty
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      color: entries.isNotEmpty ? cs.primary : cs.outline,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatSlotRangeArabic(slot, slotSpan),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          if (entries.isNotEmpty)
                            Text(
                              entries.map((e) => e.text).join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            )
                          else
                            Text(
                              'فترة فارغة',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (entries.isNotEmpty)
                      Text(
                        entries.first.mood,
                        style: const TextStyle(fontSize: 18),
                      )
                    else
                      Icon(Icons.add, size: 20, color: cs.primary),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _StatPill(
              label: 'تركيز اليوم',
              value: '${widget.focusMinutesToday} د',
            ),
            _StatPill(label: 'بومودورو', value: '${widget.pomodorosToday}'),
            _StatPill(label: 'ساعات مسجّلة', value: '${todayLogs.length}'),
          ],
        ),
        if (widget.todayCalendarEvents.isNotEmpty) ...[
          const SizedBox(height: 14),
          ...widget.todayCalendarEvents
              .take(3)
              .map(
                (ev) => Card(
                  elevation: 0,
                  color: cs.secondaryContainer.withOpacity(0.4),
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.event, size: 18),
                    title: Text(
                      ev.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${formatHourArabic(ev.startHour)} - ${formatHourArabic(ev.endHour)}',
                    ),
                  ),
                ),
              ),
        ],
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  const _StatPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
