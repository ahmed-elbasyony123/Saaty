import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_home_widgets.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: buildDesktopTheme(brightness: Brightness.dark),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: SaatyPaletteScope(
        palette: SaatyPalette.dark,
        metrics: SaatyMetrics.forWidth(1400),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  group('DesktopStatCard', () {
    testWidgets('shows the label, the value and the unit', (tester) async {
      await tester.pumpWidget(_host(
        const DesktopStatCard(label: 'تركيز اليوم', value: '3:42', unit: 'ساعة'),
      ));

      expect(find.text('تركيز اليوم'), findsOneWidget);
      expect(find.text('3:42'), findsOneWidget);
      expect(find.text('ساعة'), findsOneWidget);
    });

    testWidgets('draws a bar only when it has a progress value',
        (tester) async {
      await tester.pumpWidget(_host(
        const DesktopStatCard(label: 'أطول سلسلة', value: '12', unit: 'يوم'),
      ));
      expect(find.byType(LinearProgressIndicator), findsNothing);

      await tester.pumpWidget(_host(
        const DesktopStatCard(
          label: 'الطاقة الآن',
          value: '78',
          unit: '%',
          progress: 0.78,
        ),
      ));
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 0.78);
    });

    testWidgets('with no data it prints a dash, never a fabricated figure',
        (tester) async {
      await tester.pumpWidget(_host(
        const DesktopStatCard(label: 'الطاقة الآن'),
      ));

      expect(find.text('—'), findsOneWidget);
      expect(find.text(DesktopStatCard.emptyLabel), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('the value uses the card and hairline tokens', (tester) async {
      await tester.pumpWidget(_host(
        const DesktopStatCard(label: 'تركيز اليوم', value: '3:42'),
      ));

      final box = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(DesktopStatCard),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = box.decoration! as BoxDecoration;
      expect(decoration.color, SaatyPalette.dark.card);
      expect((decoration.border! as Border).top.color, SaatyPalette.dark.border);
    });
  });

  group('DesktopStatRow', () {
    testWidgets('lays the cards out evenly with the grid gutter between them',
        (tester) async {
      await tester.pumpWidget(_host(
        SizedBox(
          width: 1000,
          child: DesktopStatRow(
            cards: [
              for (var i = 0; i < 4; i++)
                DesktopStatCard(label: 'بطاقة $i', value: '$i'),
            ],
          ),
        ),
      ));

      final row = tester.getRect(find.byType(DesktopStatRow));
      final rects = [
        for (var i = 0; i < 4; i++)
          tester.getRect(find.byType(DesktopStatCard).at(i)),
      ];
      final each = (row.width - 3 * SaatyMetrics.gridGutter) / 4;
      for (final rect in rects) {
        expect(rect.width, closeTo(each, 1));
      }
      // RTL: the first card is the right-most one.
      expect(rects[0].right, greaterThan(rects[1].right));
      expect(rects[0].left - rects[1].right,
          closeTo(SaatyMetrics.gridGutter, 1));
    });
  });

  group('DesktopTimelineRow', () {
    testWidgets('puts the chip straight after the rail dot, before the status',
        (tester) async {
      await tester.pumpWidget(_host(
        const SizedBox(
          width: 600,
          child: DesktopTimelineRow(
            time: '09:00',
            status: 'العمل على أهم مهمة اليوم',
            category: 'تركيز',
          ),
        ),
      ));

      final time = tester.getRect(find.text('09:00'));
      final chip = tester.getRect(find.text('تركيز'));
      final status = tester.getRect(find.text('العمل على أهم مهمة اليوم'));

      // RTL: time at the right end, then the dot, then the chip, then the
      // status running to the left. The chip is adjacent to the dot, not
      // pinned to the card's far edge.
      expect(status.right, lessThan(chip.left));
      expect(chip.right, lessThan(time.left));
      expect(time.left - chip.right, lessThan(40));
    });

    testWidgets('the current row is accented', (tester) async {
      await tester.pumpWidget(_host(
        const SizedBox(
          width: 600,
          child: DesktopTimelineRow(
            time: '23:12',
            status: 'أهم مهمة اليوم · الآن',
            category: 'تركيز',
            current: true,
          ),
        ),
      ));

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(DesktopTimelineRow),
              matching: find.byType(Container),
            )
            .first,
      );
      final color = (container.decoration! as BoxDecoration).color!;
      expect(color.a, greaterThan(0));
      expect(color.r, closeTo(SaatyPalette.dark.accent.r, 0.01));
    });
  });
}
