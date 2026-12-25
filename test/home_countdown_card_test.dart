import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/home/home_countdown_card.dart';

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Padding(padding: const EdgeInsets.all(8), child: child),
        ),
      ),
    );

void main() {
  final now = DateTime(2026, 12, 25, 9, 0);

  testWidgets('the card shows the nearest dates first with the right wording',
      (tester) async {
    await tester.pumpWidget(_host(HomeCountdownCard(
      now: now,
      countdowns: [
        Countdown(id: 'far', title: 'رحلة', date: '2027-01-20'),
        Countdown(id: 'today', title: 'امتحان', date: '2026-12-25'),
        Countdown(id: 'past', title: 'تسليم', date: '2026-12-23'),
        Countdown(id: 'tomorrow', title: 'مكالمة', date: '2026-12-26'),
      ],
    )));

    expect(find.text('النهاردة'), findsOneWidget);
    expect(find.text('بكرة'), findsOneWidget);
    expect(find.text('باقي 26 يوم'), findsOneWidget);

    // Three rows are shown and the fourth is counted instead.
    expect(find.byKey(const Key('countdown-row-today')), findsOneWidget);
    expect(find.byKey(const Key('countdown-row-tomorrow')), findsOneWidget);
    expect(find.byKey(const Key('countdown-row-far')), findsOneWidget);
    expect(find.byKey(const Key('countdown-row-past')), findsNothing);
    expect(find.byKey(const Key('countdown-more')), findsOneWidget);
    expect(find.text('و1 كمان'), findsOneWidget);

    // Nearest first: today, then tomorrow, then the far date.
    final todayY = tester.getTopLeft(find.byKey(const Key('countdown-row-today'))).dy;
    final tomorrowY =
        tester.getTopLeft(find.byKey(const Key('countdown-row-tomorrow'))).dy;
    final farY = tester.getTopLeft(find.byKey(const Key('countdown-row-far'))).dy;
    expect(todayY, lessThan(tomorrowY));
    expect(tomorrowY, lessThan(farY));
  });

  testWidgets('the empty state is one honest line', (tester) async {
    await tester.pumpWidget(_host(HomeCountdownCard(
      now: now,
      countdowns: const [],
      onAdd: () {},
    )));

    expect(find.byKey(const Key('countdown-empty')), findsOneWidget);
    expect(find.text('مفيش مناسبات متسجلة — ضيف تاريخ مهم'), findsOneWidget);
    expect(find.byKey(const Key('countdown-more')), findsNothing);
    expect(find.byKey(const Key('countdown-add')), findsOneWidget);
  });

  testWidgets('a row opens the editor and its delete asks the owner',
      (tester) async {
    Countdown? edited;
    Countdown? deleted;
    await tester.pumpWidget(_host(HomeCountdownCard(
      now: now,
      countdowns: [
        Countdown(id: 'today', title: 'امتحان', date: '2026-12-25'),
      ],
      onEdit: (c) => edited = c,
      onDelete: (c) => deleted = c,
    )));

    await tester.tap(find.byKey(const Key('countdown-row-today')));
    await tester.pump();
    expect(edited?.id, 'today');

    await tester.tap(find.byKey(const Key('countdown-delete-today')));
    await tester.pump();
    expect(deleted?.id, 'today');
  });
}
