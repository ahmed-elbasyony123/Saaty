import 'package:flutter/material.dart';

import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';

/// One card of the home screen's stat row: a muted label, a large value, an
/// optional unit, and optionally a thin progress bar underneath.
class DesktopStatCard extends StatelessWidget {
  const DesktopStatCard({
    super.key,
    required this.label,
    this.value,
    this.unit,
    this.progress,
  });

  final String label;

  /// The figure, or null when there is nothing to show. A null value prints a
  /// dash and [emptyLabel] rather than a plausible-looking zero.
  final String? value;
  final String? unit;

  /// Shown in place of the unit when [value] is null.
  static const String emptyLabel = 'لا توجد بيانات';

  /// 0 to 1 when the card shows a bar, null when it does not.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
        border: Border.all(color: palette.border, width: SaatyShape.hairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SaatyType.bodyStyle(palette.inkTertiary, size: 12),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SaatyType.headingStyle(
                    value == null ? palette.inkTertiary : palette.inkPrimary,
                    size: 22,
                  ).copyWith(fontFeatures: SaatyType.tabular),
                ),
              ),
              if (value == null) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    emptyLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
                  ),
                ),
              ] else if (unit != null) ...[
                const SizedBox(width: 4),
                Text(
                  unit!,
                  style: SaatyType.bodyStyle(palette.inkTertiary, size: 12),
                ),
              ],
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress!.clamp(0, 1),
                minHeight: 4,
                backgroundColor: palette.border,
                valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The home screen's four-card stat row. Cards share the width evenly and the
/// row never wraps: the numbers are the first thing read on the screen.
class DesktopStatRow extends StatelessWidget {
  const DesktopStatRow({super.key, required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: SaatyMetrics.gridGutter),
          Expanded(child: cards[i]),
        ],
      ],
    );
  }
}

/// A row of the day timeline: the time at the far end, a rail dot, the
/// category chip immediately after the dot, then the status text.
///
/// The chip sits next to the dot rather than pinned to the card's edge; that
/// is what removes the dead gap in the middle of every row.
class DesktopTimelineRow extends StatelessWidget {
  const DesktopTimelineRow({
    super.key,
    required this.time,
    required this.status,
    required this.category,
    this.current = false,
    this.showRail = true,
  });

  final String time;
  final String status;
  final String category;

  /// The row the clock is inside: accent wash, accent dot, accent text.
  final bool current;

  /// False for the last row, so the rail does not dangle past it.
  final bool showRail;

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    final ink = current ? palette.inkPrimary : palette.inkSecondary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: current ? palette.accent.withValues(alpha: 0.10) : null,
        borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              time,
              textDirection: TextDirection.ltr,
              style: SaatyType.bodyStyle(
                current ? palette.accent : palette.inkTertiary,
                size: 12,
              ).copyWith(fontFeatures: SaatyType.tabular),
            ),
          ),
          const SizedBox(width: 8),
          _railDot(palette),
          const SizedBox(width: 8),
          _categoryChip(palette),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.start,
              style: SaatyType.bodyStyle(ink, size: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _railDot(SaatyPalette palette) {
    return SizedBox(
      width: 8,
      height: 22,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (showRail)
            Positioned(
              top: 0,
              bottom: 0,
              child: Container(width: 1, color: palette.border),
            ),
          Container(
            width: current ? 7 : 5,
            height: current ? 7 : 5,
            decoration: BoxDecoration(
              color: current ? palette.accent : palette.border,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryChip(SaatyPalette palette) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: palette.sidebar,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border, width: SaatyShape.hairline),
      ),
      child: Text(
        category,
        style: SaatyType.bodyStyle(palette.inkTertiary, size: 10.5),
      ),
    );
  }
}
