import 'dart:math';
import 'package:flutter/material.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import 'saaty_lottie.dart';
import 'tactile_button.dart';

class StreakCelebrationDialog extends StatefulWidget {
  final int streakDays;
  final int xpEarned;

  const StreakCelebrationDialog({
    super.key,
    required this.streakDays,
    required this.xpEarned,
  });

  @override
  State<StreakCelebrationDialog> createState() =>
      _StreakCelebrationDialogState();
}

class _StreakCelebrationDialogState extends State<StreakCelebrationDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _confettiCtrl;

  @override
  void initState() {
    super.initState();
    HapticService.success();
    SoundService.celebrate();
    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..forward();
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _confettiCtrl,
                builder: (_, __) => CustomPaint(
                  painter: _ConfettiBurstPainter(_confettiCtrl.value),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: const Color(0xFFFF9600), width: 3),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF9600).withOpacity(0.32),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SaatyLottie(
                  assetName: 'mascot_fire_streak.json',
                  size: 138,
                  fallbackIcon: Icons.local_fire_department_rounded,
                  fallbackColor: Color(0xFFFF9600),
                ),
                const SizedBox(height: 8),
                TweenAnimationBuilder<int>(
                  tween: IntTween(begin: 0, end: widget.streakDays),
                  duration: const Duration(milliseconds: 700),
                  builder: (_, val, __) => Text(
                    '$val يوم سلسلة!',
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFF9600),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'ممتاز! حافظت على شعلتك اليوم وكسبت +${widget.xpEarned} XP',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 20),
                TactileButton(
                  label: 'كمّل تألّقك 🔥',
                  color: const Color(0xFF58CC02),
                  fullWidth: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfettiBurstPainter extends CustomPainter {
  final double progress;
  _ConfettiBurstPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height * 0.35);
    final colors = [
      const Color(0xFFFF9600),
      const Color(0xFF58CC02),
      const Color(0xFF1CB0F6),
      const Color(0xFFFFC800),
      const Color(0xFFCE82FF),
    ];
    final paint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 28; i++) {
      final angle = (i / 28) * 2 * pi;
      final dist = (60 + (i % 4) * 35) * Curves.easeOut.transform(progress);
      final dx = center.dx + cos(angle) * dist;
      final dy = center.dy + sin(angle) * dist + progress * progress * 80;
      paint.color = colors[i % colors.length].withOpacity((1 - progress).clamp(0.0, 1.0));
      canvas.drawCircle(Offset(dx, dy), 4.5, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiBurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
