import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_grid.dart';
import 'package:saaty_journal/widgets/desktop/desktop_home_grid.dart';
import 'package:saaty_journal/widgets/desktop/desktop_home_widgets.dart';

/// #84's composition rule: the countdown sits on the shell grid, four columns
/// wide, inside the content column, and never as a stretched band.
void main() {
  final now = DateTime(2026, 12, 25, 9, 0);

  Widget host(Widget child, {double width = 1140}) {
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

  testWidgets('the countdown card takes four of the twelve columns',
      (tester) async {
    const width = 1140.0;
    await tester.pumpWidget(host(
      DesktopHomeGrid(
        statRow: const SizedBox(height: 70),
        timerCard: const SizedBox(height: 300),
        timelineCard: const SizedBox(height: 300),
        extraRows: [
          DesktopGridRow(
            cells: [
              DesktopCell(
                4,
                DesktopCountdownCard(
                  now: now,
                  countdowns: [
                    Countdown(id: 'today', title: 'امتحان', date: '2026-12-25'),
                    Countdown(id: 'tomorrow', title: 'مكالمة', date: '2026-12-26'),
                  ],
                ),
              ),
              const DesktopCell(8, SizedBox.shrink()),
            ],
          ),
        ],
      ),
    ));

    final card = tester.getRect(find.byKey(const Key('desktop-countdown-card')));
    final row = tester.getRect(find.byType(DesktopGridRow));
    final expected = (row.width - SaatyMetrics.gridGutter) * 4 / 12;
    expect(card.width, closeTo(expected, 1));
    // Not a band: the card leaves the rest of the row to the empty columns.
    expect(card.width, lessThan(row.width * 0.4));
    // RTL: the card is the right-hand cell of the row.
    expect(card.right, closeTo(row.right, 1));
  });

  testWidgets('the desktop card shows the nearest dates and counts the rest',
      (tester) async {
    await tester.pumpWidget(host(
      SizedBox(
        width: 380,
        child: DesktopCountdownCard(
          now: now,
          countdowns: [
            Countdown(id: 'today', title: 'امتحان', date: '2026-12-25'),
            Countdown(id: 'tomorrow', title: 'مكالمة', date: '2026-12-26'),
            Countdown(id: 'past', title: 'تسليم', date: '2026-12-24'),
            Countdown(id: 'far', title: 'رحلة', date: '2027-02-01'),
          ],
        ),
      ),
    ));

    expect(find.text('النهاردة'), findsOneWidget);
    expect(find.text('بكرة'), findsOneWidget);
    expect(find.text('باقي 38 يوم'), findsOneWidget);
    // The fourth row is counted, not drawn.
    expect(find.byKey(const Key('desktop-countdown-row-past')), findsNothing);
    expect(find.text('و1 كمان'), findsOneWidget);
  });

  testWidgets('the desktop card has an empty state of its own',
      (tester) async {
    await tester.pumpWidget(host(
      const SizedBox(
        width: 380,
        child: DesktopCountdownCard(countdowns: []),
      ),
    ));
    expect(find.byKey(const Key('desktop-countdown-empty')), findsOneWidget);
  });
}
