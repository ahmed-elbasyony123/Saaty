import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';
import 'desktop_grid.dart';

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

/// The countdown card on the desktop home grid (#101).
///
/// Content-sized like every other card on the grid: it holds the nearest dates
/// and a count of the rest, and it never stretches to fill a band. Tap a row to
/// edit it, tap the plus to add one.
class DesktopCountdownCard extends StatelessWidget {
  const DesktopCountdownCard({
    super.key,
    required this.countdowns,
    this.now,
    this.onAdd,
    this.onEdit,
    this.visibleCount = 3,
  });

  final List<Countdown> countdowns;
  final DateTime? now;
  final VoidCallback? onAdd;
  final ValueChanged<Countdown>? onEdit;
  final int visibleCount;

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    final sorted = sortCountdownsForDisplay(countdowns, now: now);
    final shown = sorted.take(visibleCount).toList();
    final hidden = sorted.length - shown.length;

    return DesktopCard(
      key: const Key('desktop-countdown-card'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'عداد تنازلي',
                style: SaatyType.labelStyle(palette.inkTertiary, size: 12),
              ),
              const Spacer(),
              if (onAdd != null)
                IconButton(
                  key: const Key('desktop-countdown-add'),
                  tooltip: 'ضيف تاريخ مهم',
                  visualDensity: VisualDensity.compact,
                  onPressed: onAdd,
                  icon: Icon(
                    Icons.add_rounded,
                    size: 18,
                    color: palette.inkTertiary,
                  ),
                ),
            ],
          ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Text(
                'مفيش مناسبات متسجلة — ضيف تاريخ مهم',
                key: const Key('desktop-countdown-empty'),
                style: SaatyType.bodyStyle(palette.inkTertiary, size: 12),
              ),
            )
          else ...[
            for (final countdown in shown)
              InkWell(
                key: Key('desktop-countdown-row-${countdown.id}'),
                borderRadius: BorderRadius.circular(8),
                onTap: onEdit == null ? null : () => onEdit!(countdown),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      if (countdown.emoji != null &&
                          countdown.emoji!.isNotEmpty)
                        Text(
                          countdown.emoji!,
                          style: const TextStyle(fontSize: 15),
                        )
                      else
                        Icon(
                          Icons.event_outlined,
                          size: 15,
                          color: palette.inkTertiary,
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          countdown.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SaatyType.bodyStyle(palette.inkPrimary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        countdown.wording(now: now) ?? countdown.date,
                        style: SaatyType.labelStyle(
                          (countdown.daysLeft(now: now) ?? 0) < 0
                              ? palette.inkTertiary
                              : palette.accent,
                          size: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (hidden > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'و$hidden كمان',
                  key: const Key('desktop-countdown-more'),
                  style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
