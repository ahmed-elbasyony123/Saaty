import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_home_grid.dart';

Widget _host(Widget child, {double width = 1140}) {
  return MaterialApp(
    theme: buildDesktopTheme(brightness: Brightness.dark),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: SaatyPaletteScope(
        palette: SaatyPalette.dark,
        metrics: SaatyMetrics.forWidth(1400),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('the timer takes seven twelfths and the timeline five',
      (tester) async {
    const timerKey = Key('timer');
    const timelineKey = Key('timeline');

    await tester.pumpWidget(_host(
      DesktopHomeGrid(
        statRow: const SizedBox(key: Key('stats'), height: 70),
        timerCard: const SizedBox(key: timerKey, height: 400),
        timelineCard: const SizedBox(key: timelineKey, height: 400),
      ),
    ));

    final timer = tester.getRect(find.byKey(timerKey));
    final timeline = tester.getRect(find.byKey(timelineKey));

    // The timer is the hero: it is the wider of the two.
    expect(timer.width, greaterThan(timeline.width));
    expect(timer.width / (timer.width + timeline.width), closeTo(7 / 12, 0.01));
    expect(
      timer.left - timeline.right,
      closeTo(SaatyMetrics.gridGutter, 1),
    );
    // RTL: the timer is the right-hand card.
    expect(timer.right, greaterThan(timeline.right));
  });

  testWidgets('the stat row sits above the split with the grid gutter between',
      (tester) async {
    await tester.pumpWidget(_host(
      DesktopHomeGrid(
        statRow: const SizedBox(key: Key('stats'), height: 70),
        timerCard: const SizedBox(key: Key('timer'), height: 400),
        timelineCard: const SizedBox(key: Key('timeline'), height: 400),
      ),
    ));

    final stats = tester.getRect(find.byKey(const Key('stats')));
    final timer = tester.getRect(find.byKey(const Key('timer')));

    expect(timer.top - stats.bottom, closeTo(SaatyMetrics.gridGutter, 1));
    expect(stats.width, timer.width + timelineWidth(tester));
  });
}

double timelineWidth(WidgetTester tester) =>
    tester.getRect(find.byKey(const Key('timeline'))).width +
    SaatyMetrics.gridGutter;
