import 'dart:math';
import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import 'saaty_lottie.dart';
import 'tactile_button.dart';

/// Result returned by [PomodoroCompleteDialog].
class PomodoroCompleteResult {
  final String action; // 'start_break' | 'journal' | 'done'
  final bool markMilestoneDone;

  const PomodoroCompleteResult({
    required this.action,
    this.markMilestoneDone = false,
  });
}

class PomodoroCompleteDialog extends StatefulWidget {
  final int durationMinutes;
  final int xpEarned;
  final String nextPhaseLabel;
  final String? goalTitle;
  final int? goalTotalMinutes;
  final String? milestoneText;
  final int? milestoneTotalMinutes;
  final bool milestoneCanComplete;
  final bool hardMode;

  const PomodoroCompleteDialog({
    super.key,
    required this.durationMinutes,
    required this.xpEarned,
    required this.nextPhaseLabel,
    this.goalTitle,
    this.goalTotalMinutes,
    this.milestoneText,
    this.milestoneTotalMinutes,
    this.milestoneCanComplete = false,
    this.hardMode = false,
  });

  @override
  State<PomodoroCompleteDialog> createState() => _PomodoroCompleteDialogState();
}

class _PomodoroCompleteDialogState extends State<PomodoroCompleteDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _confettiCtrl;
  bool _markDone = false;

  @override
  void initState() {
    super.initState();
    HapticService.success();
    SoundService.celebrate();
    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..forward();
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  void _close(String action) {
    HapticService.tap();
    Navigator.of(context).pop(
      PomodoroCompleteResult(action: action, markMilestoneDone: _markDone),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const teal = Color(0xFF14B8A6);
    const gold = Color(0xFFFFB703);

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
                  painter: _PomoConfettiPainter(_confettiCtrl.value),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: teal, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: teal.withOpacity(0.28),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SaatyLottie(
                    assetName: 'mascot_pomo_done.json',
                    size: 136,
                    fallbackIcon: Icons.emoji_events_rounded,
                    fallbackColor: teal,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'أحسنت! جلسة تركيز مكتملة 🎉',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _RewardBadge(
                        icon: Icons.timer_rounded,
                        label: '${widget.durationMinutes} دقيقة',
                        color: teal,
                      ),
                      _RewardBadge(
                        icon: Icons.bolt_rounded,
                        label: '+${widget.xpEarned} XP',
                        color: gold,
                      ),
                      if (widget.hardMode)
                        const _RewardBadge(
                          icon: Icons.lock_rounded,
                          label: 'الوضع الصارم',
                          color: Color(0xFFEF4444),
                        ),
                    ],
                  ),
                  if (widget.goalTitle != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withOpacity(0.55),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.flag_rounded,
                                  size: 16, color: teal),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  widget.goalTitle!,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              if (widget.goalTotalMinutes != null)
                                Text(
                                  formatDurationMinutesArabic(
                                    widget.goalTotalMinutes!,
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: cs.primary,
                                  ),
                                ),
                            ],
                          ),
                          if (widget.milestoneText != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(Icons.subdirectory_arrow_left,
                                    size: 15, color: Colors.grey),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    widget.milestoneText!,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                if (widget.milestoneTotalMinutes != null)
                                  Text(
                                    formatDurationMinutesArabic(
                                      widget.milestoneTotalMinutes!,
                                    ),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: cs.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (widget.milestoneCanComplete &&
                      widget.milestoneText != null) ...[
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      value: _markDone,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        'تعليم "${widget.milestoneText}" كمكتملة ✓',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onChanged: (v) {
                        HapticService.select();
                        setState(() => _markDone = v ?? false);
                      },
                    ),
                  ],
                  const SizedBox(height: 16),
                  TactileButton(
                    label: 'ابدأ ${widget.nextPhaseLabel}',
                    icon: Icons.coffee_rounded,
                    color: teal,
                    fullWidth: true,
                    onPressed: () => _close('start_break'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _close('journal'),
                          icon: const Icon(Icons.bookmark_add_outlined,
                              size: 18),
                          label: const Text('حفظ باليوميات'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextButton(
                          onPressed: () => _close('done'),
                          child: const Text('تم'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RewardBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _RewardBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _PomoConfettiPainter extends CustomPainter {
  final double progress;
  _PomoConfettiPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height * 0.3);
    const colors = [
      Color(0xFF14B8A6),
      Color(0xFF58CC02),
      Color(0xFFFFB703),
      Color(0xFF1CB0F6),
      Color(0xFFFF9600),
      Color(0xFFCE82FF),
    ];
    final paint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 34; i++) {
      final angle = (i / 34) * 2 * pi;
      final dist = (55 + (i % 5) * 32) * Curves.easeOut.transform(progress);
      final dx = center.dx + cos(angle) * dist;
      final dy = center.dy + sin(angle) * dist + progress * progress * 90;
      paint.color = colors[i % colors.length]
          .withOpacity((1 - progress).clamp(0.0, 1.0));
      canvas.drawCircle(Offset(dx, dy), i.isEven ? 4.5 : 3.5, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PomoConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
