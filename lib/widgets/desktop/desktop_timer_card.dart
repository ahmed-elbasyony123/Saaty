import 'package:flutter/material.dart';

import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';

/// The hero card of the desktop home screen: the live countdown, the task, and
/// the controls, laid out the way the approved mockup fixes them.
///
/// It is presentational on purpose: the shell passes the numbers and the
/// callbacks, so the same card can sit in Home, in the cinema view, or behind
/// Mini Mode later without owning any timer state.
class DesktopTimerCard extends StatelessWidget {
  const DesktopTimerCard({
    super.key,
    required this.phaseLabel,
    required this.sessionLabel,
    required this.remaining,
    required this.taskName,
    required this.meta,
    required this.progress,
    required this.isRunning,
    this.stepIndex = 0,
    this.stepCount = 0,
    this.onToggle,
    this.onEnd,
    this.onShortBreak,
    this.onMinimize,
    this.onOpenTask,
    this.hint,
  });

  /// e.g. "جلسة تركيز".
  final String phaseLabel;

  /// e.g. "جلسة 3 من 4"; hidden when null.
  final String? sessionLabel;

  /// The countdown, already formatted: "08:12".
  final String remaining;

  final String taskName;

  /// e.g. "25 دقيقة · بدأت 23:29".
  final String meta;

  /// 0 to 1 around the ring.
  final double progress;

  final bool isRunning;

  /// Which of the session's steps is running, for the dot row.
  final int stepIndex;
  final int stepCount;

  final VoidCallback? onToggle;
  final VoidCallback? onEnd;
  final VoidCallback? onShortBreak;
  final VoidCallback? onMinimize;
  final VoidCallback? onOpenTask;

  /// The keyboard hint line under the dots.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    final metrics = SaatyPaletteScope.metricsOf(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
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
                phaseLabel,
                style: SaatyType.headingStyle(palette.inkPrimary, size: 15),
              ),
              const Spacer(),
              if (sessionLabel != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: palette.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    sessionLabel!,
                    style: SaatyType.bodyStyle(palette.accent, size: 11),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Center(
            child: _ring(palette, metrics),
          ),
          const SizedBox(height: 16),
          Text(
            taskName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: SaatyType.headingStyle(palette.inkPrimary, size: 16),
          ),
          const SizedBox(height: 4),
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: SaatyType.bodyStyle(palette.inkTertiary, size: 11.5),
          ),
          if (stepCount > 0) ...[
            const SizedBox(height: 10),
            Center(child: _steps(palette)),
          ],
          if (hint != null) ...[
            const SizedBox(height: 8),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: SaatyType.bodyStyle(palette.inkTertiary, size: 10.5),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: onToggle,
            style: FilledButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: const Color(0xFF06131A),
              minimumSize: const Size.fromHeight(42),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
              ),
            ),
            child: Text(
              isRunning ? 'إيقاف مؤقت' : 'ابدأ بومودورو',
              style: SaatyType.labelStyle(const Color(0xFF06131A), size: 14),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onEnd,
                  style: _secondary(palette),
                  child: Text(
                    'إنهاء الجلسة',
                    style: SaatyType.labelStyle(palette.inkSecondary, size: 13),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: onShortBreak,
                  style: _secondary(palette),
                  child: Text(
                    'راحة قصيرة',
                    style: SaatyType.labelStyle(palette.inkSecondary, size: 13),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _roundAction(
                palette,
                icon: Icons.menu,
                tooltip: 'المهمة الحالية',
                onPressed: onOpenTask,
              ),
              const SizedBox(width: 10),
              _roundAction(
                palette,
                icon: Icons.open_in_full,
                tooltip: 'تصغير النافذة',
                onPressed: onMinimize,
              ),
              const SizedBox(width: 10),
              _roundAction(
                palette,
                icon: Icons.remove,
                tooltip: 'أقل',
                onPressed: onMinimize,
              ),
            ],
          ),
        ],
      ),
    );
  }

  ButtonStyle _secondary(SaatyPalette palette) => OutlinedButton.styleFrom(
        side: BorderSide(color: palette.border, width: SaatyShape.hairline),
        minimumSize: const Size.fromHeight(38),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
        ),
      );

  Widget _roundAction(
    SaatyPalette palette, {
    required IconData icon,
    required String tooltip,
    VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 34,
        height: 30,
        child: Material(
          color: palette.sidebar,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onPressed,
            child: Icon(icon, size: 15, color: palette.inkTertiary),
          ),
        ),
      ),
    );
  }

  Widget _ring(SaatyPalette palette, SaatyMetrics metrics) {
    final size = metrics.timerRingSize;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: progress.clamp(0, 1),
              strokeWidth: size >= 240 ? 7 : 6,
              backgroundColor: palette.border,
              valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                remaining,
                textDirection: TextDirection.ltr,
                style: SaatyType.clockStyle(
                  palette.inkPrimary,
                  size: metrics.countdownFontSize,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'متبقي',
                style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _steps(SaatyPalette palette) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < stepCount; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Container(
            width: i == stepIndex ? 18 : 12,
            height: 4,
            decoration: BoxDecoration(
              color: i <= stepIndex ? palette.accent : palette.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ],
    );
  }
}
