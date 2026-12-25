import 'package:flutter/material.dart';

import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';

/// One cell of the shell's twelve-column grid.
///
/// [span] is a number of columns of [SaatyMetrics.gridColumns], so a cell that
/// asks for 7 is seven twelfths of the content column on every screen that
/// uses the grid.
@immutable
class DesktopCell {
  const DesktopCell(this.span, this.child);

  final int span;
  final Widget child;
}

/// A row of the shell grid.
///
/// The columns are flex weights, exactly as the home grid and the insights
/// rows express them: a 7/5 split stays 7/5 at every window width between
/// [SaatyMetrics.collapseBelow] and [SaatyMetrics.wideAt], and the content
/// column above the row is what caps the width. Cells are top-aligned and keep
/// their own height, so no card is stretched to match a taller neighbour.
class DesktopGridRow extends StatelessWidget {
  const DesktopGridRow({
    super.key,
    required this.cells,
    this.equalHeight = false,
  });

  final List<DesktopCell> cells;

  /// True when the row should read as one band of cards of equal height. Left
  /// false, every card is exactly as tall as its own content.
  final bool equalHeight;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < cells.length; i++) ...[
          if (i > 0) const SizedBox(width: SaatyMetrics.gridGutter),
          Expanded(flex: cells[i].span, child: cells[i].child),
        ],
      ],
    );
    if (!equalHeight) return row;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) const SizedBox(width: SaatyMetrics.gridGutter),
            Expanded(flex: cells[i].span, child: cells[i].child),
          ],
        ],
      ),
    );
  }
}

/// A wrapping grid of cards, each [span] columns wide.
///
/// A screen that draws a list of items (goals, shop rows, journal slots) uses
/// this instead of a vertical stack: the items sit [SaatyMetrics.gridColumns]
/// divided by [span] to a row, separated by the grid gutter, and each card is
/// only as tall as what it holds.
class DesktopGridFlow extends StatelessWidget {
  const DesktopGridFlow({
    super.key,
    required this.span,
    required this.children,
    this.runSpacing,
  });

  /// Columns per card: 6 for two to a row, 4 for three, 3 for four.
  final int span;
  final List<Widget> children;
  final double? runSpacing;

  @override
  Widget build(BuildContext context) {
    final perRow = (SaatyMetrics.gridColumns ~/ span.clamp(1, 12)).clamp(1, 12);
    final spacing = runSpacing ?? SaatyMetrics.gridGutter;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cellWidth = (width - spacing * (perRow - 1)) / perRow;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children)
              SizedBox(width: cellWidth, child: child),
          ],
        );
      },
    );
  }
}

/// The card treatment every desktop screen shares: the palette's card surface,
/// the [SaatyShape.cardRadius] corner, one hairline border, and the padding the
/// current window width asks for.
class DesktopCard extends StatelessWidget {
  const DesktopCard({
    super.key,
    required this.child,
    this.padding,
    this.accent = false,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;

  /// Draws the accent instead of the hairline, for a card that is the point of
  /// the screen (the league you are in, the goal you are working on).
  final bool accent;

  /// Overrides the surface, for the few cards that sit a step above it.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    final metrics = SaatyPaletteScope.metricsOf(context);
    return Container(
      padding: padding ?? EdgeInsets.all(metrics.cardPadding),
      decoration: BoxDecoration(
        color: color ?? palette.card,
        borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
        border: Border.all(
          color: accent ? palette.accent : palette.border,
          width: SaatyShape.hairline,
        ),
      ),
      child: child,
    );
  }
}

/// The heading line above a desktop screen's grid: the screen's own title on
/// the start side, its controls on the end side, both sized to their content
/// rather than pushed to the edges of a band.
class DesktopScreenHeader extends StatelessWidget {
  const DesktopScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.leading,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        // Expanded, not a bare Column: the trailing slot grew to four sub-tabs
        // on السلسلة (#103) and a natural-width title pushed the row over the
        // edge. The title keeps its own size; it just absorbs the slack.
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: SaatyType.headingStyle(palette.inkPrimary, size: 18),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: SaatyType.bodyStyle(palette.inkTertiary, size: 12),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (trailing != null) trailing!,
      ],
    );
  }
}
