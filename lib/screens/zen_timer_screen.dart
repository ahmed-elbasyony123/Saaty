import 'dart:async';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import '../services/haptic_service.dart';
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

class _ZenTimerScreenState extends State<ZenTimerScreen> {
  late int _remainingSec;
  bool _running = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _remainingSec = widget.initialMinutes * 60;
    _startTicker();
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_running) return;
      if (_remainingSec > 0) {
        setState(() => _remainingSec--);
      } else {
        _timer?.cancel();
        HapticService.success();
        widget.onSessionCompleted();
        setState(() => _running = false);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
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
                      icon: _running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: const Color(0xFF14B8A6),
                      onPressed: () {
                        HapticService.medium();
                        setState(() => _running = !_running);
                      },
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      ),
                      onPressed: () => setState(() {
                        HapticService.tap();
                        _running = false;
                        _remainingSec = widget.initialMinutes * 60;
                      }),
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
