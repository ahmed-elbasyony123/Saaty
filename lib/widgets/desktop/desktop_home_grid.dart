import 'package:flutter/material.dart';

import '../../theme/desktop_tokens.dart';

/// The home screen's composition, as the approved mockup fixes it: a stat row
/// across the top, then the timer as the hero at seven twelfths beside the day
/// timeline at five twelfths.
///
/// The grid is expressed as flex so the split stays 7/5 at every window width;
/// the content column above it is what actually caps the width.
class DesktopHomeGrid extends StatelessWidget {
  const DesktopHomeGrid({
    super.key,
    required this.statRow,
    required this.timerCard,
    required this.timelineCard,
    this.timerFlex = 7,
    this.timelineFlex = 5,
    this.extraRows = const <Widget>[],
  });

  final Widget statRow;
  final Widget timerCard;
  final Widget timelineCard;
  final int timerFlex;
  final int timelineFlex;

  /// Rows the screen adds under the split, each already a grid row. They are
  /// stacked at the grid gutter, so a card that sits beside empty columns keeps
  /// its own width instead of being stretched into a band.
  final List<Widget> extraRows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        statRow,
        const SizedBox(height: SaatyMetrics.gridGutter),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: timerFlex, child: timerCard),
              const SizedBox(width: SaatyMetrics.gridGutter),
              Expanded(flex: timelineFlex, child: timelineCard),
            ],
          ),
        ),
        for (final row in extraRows) ...[
          const SizedBox(height: SaatyMetrics.gridGutter),
          row,
        ],
      ],
    );
  }
}
