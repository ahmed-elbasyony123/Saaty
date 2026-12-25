import 'dart:async';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../models/app_models.dart';
import '../platform/platform.dart';
import '../services/ai_autopilot_service.dart';
import '../services/haptic_service.dart';

class WatchScreen extends StatefulWidget {
  final int focusMinutes;
  final int streakDays;
  final List<Goal> goals;
  final Future<void> Function(JournalEntry entry) onQuickLog;
  final VoidCallback? onExitWatchPreview;

  const WatchScreen({
    super.key,
    required this.focusMinutes,
    required this.streakDays,
    required this.goals,
    required this.onQuickLog,
    this.onExitWatchPreview,
  });

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  late int _remainingSec;
  bool _running = false;
  Timer? _timer;
  stt.SpeechToText? _speech;
  bool _listening = false;
  String _status = 'اضغط الميكروفون للتسجيل من المعصم';

  bool get _supportsVoice =>
      AppDependencies.currentOrNull?.capabilities.supportsVoiceDictation ??
      PlatformCapabilities.current().supportsVoiceDictation;

  @override
  void initState() {
    super.initState();
    _remainingSec = widget.focusMinutes * 60;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _speech?.stop();
    super.dispose();
  }

  void _toggleTimer() {
    HapticService.medium();
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remainingSec > 0) {
        setState(() => _remainingSec--);
      } else {
        _timer?.cancel();
        HapticService.success();
        setState(() {
          _running = false;
          _remainingSec = widget.focusMinutes * 60;
          _status = 'انتهت الجلسة! 🎉';
        });
      }
    });
  }

  Future<void> _voiceQuickLog() async {
    if (!_supportsVoice) return;
    HapticService.tap();
    final speech = _speech ??= stt.SpeechToText();
    if (_listening) {
      await speech.stop();
      if (!mounted) return;
      setState(() => _listening = false);
      return;
    }
    final ok = await speech.initialize();
    if (!mounted) return;
    if (!ok) {
      setState(() => _status = 'اسمح بصلاحية الميكروفون');
      return;
    }
    setState(() {
      _listening = true;
      _status = 'تحدث الآن...';
    });
    String captured = '';
    await speech.listen(
      localeId: 'ar_EG',
      listenFor: const Duration(seconds: 12),
      onResult: (res) async {
        captured = res.recognizedWords.trim();
        if (mounted) setState(() => _status = captured);
        if (res.finalResult && captured.isNotEmpty) {
          final auto = AiAutoPilotService.classifyText(captured, widget.goals);
          final entry = JournalEntry(
            id: 'w_${DateTime.now().millisecondsSinceEpoch}',
            date: formatDateKey(DateTime.now()),
            hour: DateTime.now().hour,
            text: captured,
            category: auto.category,
            mood: auto.mood,
            goalId: auto.matchedGoalId,
          );
          await widget.onQuickLog(entry);
          if (mounted) {
            setState(() {
              _listening = false;
              _status = 'تم الحفظ (${auto.category}) ✓';
            });
          }
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = (_remainingSec ~/ 60).toString().padLeft(2, '0');
    final s = (_remainingSec % 60).toString().padLeft(2, '0');
    final total = widget.focusMinutes * 60;
    final pct = total > 0 ? _remainingSec / total : 1.0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: Container(
            width: 240,
            height: 240,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF111827),
              border: Border.all(color: const Color(0xFF0F766E), width: 3),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.local_fire_department_rounded,
                      color: Color(0xFFFF9600),
                      size: 16,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '${widget.streakDays}',
                      style: const TextStyle(
                        color: Color(0xFFFF9600),
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    if (widget.onExitWatchPreview != null) ...[
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () {
                          HapticService.tap();
                          widget.onExitWatchPreview?.call();
                        },
                        child: const Icon(Icons.close, color: Colors.white54, size: 16),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: pct,
                        strokeWidth: 6,
                        color: const Color(0xFF14B8A6),
                        backgroundColor: Colors.white12,
                      ),
                      Center(
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            '$m:$s',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 22,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filled(
                      onPressed: _toggleTimer,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                      ),
                      icon: Icon(
                        _running ? Icons.pause : Icons.play_arrow,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton.filled(
                      onPressed: _voiceQuickLog,
                      style: IconButton.styleFrom(
                        backgroundColor:
                            _listening ? Colors.red : const Color(0xFFFF9600),
                      ),
                      icon: Icon(
                        _listening ? Icons.stop : Icons.mic,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
