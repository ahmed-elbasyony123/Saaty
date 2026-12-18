import 'dart:async';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import '../services/haptic_service.dart';
import '../services/notification_service.dart';
import '../services/pomodoro_service.dart';
import '../services/sound_service.dart';
import '../widgets/saaty_lottie.dart';
import '../widgets/tactile_button.dart';

class ZenTimerScreen extends StatefulWidget {
  final int initialMinutes;
  final String currentTask;
  final String mascotAccessory;
  final VoidCallback onSessionCompleted;

  const ZenTimerScreen({
    super.key,
    required this.initialMinutes,
    required this.currentTask,
    this.mascotAccessory = '',
    required this.onSessionCompleted,
  });

  @override
  State<ZenTimerScreen> createState() => _ZenTimerScreenState();
}

class _ZenTimerScreenState extends State<ZenTimerScreen>
    with WidgetsBindingObserver {
  late int _remainingSec;
  int? _endTimeEpochMs;
  bool _running = true;
  bool _completed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _remainingSec = widget.initialMinutes * 60;
    _startRun();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncWithClock();
    }
  }

  void _startRun() {
    final endMs =
        DateTime.now().millisecondsSinceEpoch + (_remainingSec * 1000);
    _endTimeEpochMs = endMs;
    _running = true;
    _completed = false;
    unawaited(
      NotificationService.instance.schedulePomodoroEnd(
        endTime: DateTime.fromMillisecondsSinceEpoch(endMs),
        phase: PomodoroPhase.focus,
        taskTitle: widget.currentTask,
      ),
    );
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _syncWithClock());
  }

  void _syncWithClock() {
    if (!mounted || !_running || _endTimeEpochMs == null) return;
    final remaining = PomodoroService.computeRemainingSeconds(
      endTimeEpochMs: _endTimeEpochMs!,
      nowEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
    if (remaining <= 0) {
      _timer?.cancel();
      _endTimeEpochMs = null;
      unawaited(NotificationService.instance.cancelPomodoroEnd());
      if (!_completed) {
        _completed = true;
        HapticService.success();
        SoundService.pomodoroComplete();
        widget.onSessionCompleted();
      }
      setState(() {
        _remainingSec = 0;
        _running = false;
      });
    } else if (remaining != _remainingSec) {
      setState(() => _remainingSec = remaining);
    }
  }

  void _togglePause() {
    HapticService.medium();
    if (_running) {
      if (_endTimeEpochMs != null) {
        _remainingSec = PomodoroService.computeRemainingSeconds(
          endTimeEpochMs: _endTimeEpochMs!,
          nowEpochMs: DateTime.now().millisecondsSinceEpoch,
        );
      }
      _timer?.cancel();
      _endTimeEpochMs = null;
      unawaited(NotificationService.instance.cancelPomodoroEnd());
      setState(() => _running = false);
    } else {
      if (_remainingSec <= 0) {
        _remainingSec = widget.initialMinutes * 60;
      }
      setState(() => _startRun());
    }
  }

  void _reset() {
    HapticService.tap();
    _timer?.cancel();
    _endTimeEpochMs = null;
    unawaited(NotificationService.instance.cancelPomodoroEnd());
    setState(() {
      _running = false;
      _completed = false;
      _remainingSec = widget.initialMinutes * 60;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    unawaited(NotificationService.instance.cancelPomodoroEnd());
    super.dispose();
  }

  String _fmt(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1120),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('وضع التركيز العميق (Zen)'),
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SaatyLottie(
                  assetName: _remainingSec == 0
                      ? 'mascot_pomo_done.json'
                      : 'mascot_focus_zen.json',
                  size: 155,
                  animate: _running || _remainingSec == 0,
                  accessoryEmoji: widget.mascotAccessory,
                ),
                const SizedBox(height: 16),
                Text(
                  widget.currentTask,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  _fmt(_remainingSec),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 72,
                    fontWeight: FontWeight.w900,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TactileButton(
                      enableHaptics: false,
                      label: _running ? 'إيقاف مؤقت' : 'استئناف',
                      icon: _running
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: const Color(0xFF14B8A6),
                      onPressed: _togglePause,
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                      ),
                      onPressed: _reset,
                      icon: const Icon(Icons.refresh),
                      label: const Text('إعادة'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
