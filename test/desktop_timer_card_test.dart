import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_timer_card.dart';

Widget _host(Widget child, {double width = 660}) {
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
  testWidgets('the countdown is the hero: 60 px digits in a 260 px ring',
      (tester) async {
    await tester.pumpWidget(_host(const DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: 'جلسة 3 من 4',
      remaining: '08:12',
      taskName: 'العمل على أهم مهمة اليوم',
      meta: '25 دقيقة · بدأت 23:29',
      progress: 0.5,
      isRunning: true,
    )));

    final digits = tester.widget<Text>(find.text('08:12'));
    expect(digits.style?.fontSize, 60);
    expect(digits.style?.fontWeight, FontWeight.w800);

    final ring = tester.getSize(find.byType(CircularProgressIndicator));
    expect(ring.width, 260);
    expect(ring.height, 260);
  });

  testWidgets('shows the phase, the session badge, the task and the meta',
      (tester) async {
    await tester.pumpWidget(_host(const DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: 'جلسة 3 من 4',
      remaining: '08:12',
      taskName: 'العمل على أهم مهمة اليوم',
      meta: '25 دقيقة · بدأت 23:29',
      progress: 0.5,
      isRunning: true,
    )));

    expect(find.text('جلسة تركيز'), findsOneWidget);
    expect(find.text('جلسة 3 من 4'), findsOneWidget);
    expect(find.text('العمل على أهم مهمة اليوم'), findsOneWidget);
    expect(find.text('25 دقيقة · بدأت 23:29'), findsOneWidget);
    expect(find.text('متبقي'), findsOneWidget);
  });

  testWidgets('the primary button reads the state and calls back',
      (tester) async {
    var toggles = 0;

    await tester.pumpWidget(_host(DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '08:12',
      taskName: 'مهمة',
      meta: '25 دقيقة',
      progress: 0.5,
      isRunning: true,
      onToggle: () => toggles++,
    )));
    expect(find.text('إيقاف مؤقت'), findsOneWidget);
    await tester.tap(find.text('إيقاف مؤقت'));
    await tester.pump();
    expect(toggles, 1);

    await tester.pumpWidget(_host(DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '25:00',
      taskName: 'مهمة',
      meta: '25 دقيقة',
      progress: 0,
      isRunning: false,
      onToggle: () => toggles++,
    )));
    expect(find.text('ابدأ بومودورو'), findsOneWidget);
  });

  testWidgets('the secondary actions are there and call back', (tester) async {
    var ended = 0;
    var broke = 0;

    await tester.pumpWidget(_host(DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '08:12',
      taskName: 'مهمة',
      meta: '25 دقيقة',
      progress: 0.5,
      isRunning: true,
      onEnd: () => ended++,
      onShortBreak: () => broke++,
    )));

    await tester.tap(find.text('إنهاء الجلسة'));
    await tester.tap(find.text('راحة قصيرة'));
    await tester.pump();

    expect(ended, 1);
    expect(broke, 1);
  });

  testWidgets('the task can be renamed inside the card, without leaving it',
      (tester) async {
    final renamed = <String>[];

    await tester.pumpWidget(_host(DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '08:12',
      taskName: 'العمل على أهم مهمة اليوم',
      meta: '25 دقيقة',
      progress: 0.5,
      isRunning: true,
      onTaskChanged: renamed.add,
    )));

    // The card is still the only route on screen: renaming happens in place.
    expect(find.byType(DesktopTimerCard), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'مراجعة الكود');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(renamed, ['مراجعة الكود']);
  });

  testWidgets('the goal can be switched inside the card', (tester) async {
    final picked = <String?>[];

    await tester.pumpWidget(_host(DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '08:12',
      taskName: 'مهمة',
      meta: '25 دقيقة',
      progress: 0.5,
      isRunning: true,
      currentGoalId: 'g1',
      goals: const [
        DesktopTimerGoal(id: 'g1', label: 'هدف أول'),
        DesktopTimerGoal(id: 'g2', label: 'هدف ثانٍ'),
      ],
      onGoalChanged: picked.add,
    )));

    expect(find.text('هدف أول'), findsOneWidget);

    await tester.tap(find.text('هدف أول'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('هدف ثانٍ').last);
    await tester.pumpAndSettle();

    expect(picked, ['g2']);
  });

  testWidgets('«بدون هدف» clears the goal instead of doing nothing',
      (tester) async {
    final picked = <String?>[];

    await tester.pumpWidget(_host(DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '08:12',
      taskName: 'مهمة',
      meta: '25 دقيقة',
      progress: 0.5,
      isRunning: true,
      currentGoalId: 'g1',
      goals: const [
        DesktopTimerGoal(id: 'g1', label: 'هدف أول'),
        DesktopTimerGoal(id: 'g2', label: 'هدف ثانٍ'),
      ],
      onGoalChanged: picked.add,
    )));

    expect(find.text('هدف أول'), findsOneWidget);

    await tester.tap(find.text('هدف أول'));
    await tester.pumpAndSettle();
    // The chip and the menu item both read «بدون هدف»; the menu's is last.
    await tester.tap(find.text('بدون هدف').last);
    await tester.pumpAndSettle();

    // Null reaches the caller: the menu value is a real one, not a cancel.
    expect(picked, [null]);
  });

  testWidgets('the goal can be cleared and then picked again', (tester) async {
    final picked = <String?>[];

    await tester.pumpWidget(_host(DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '08:12',
      taskName: 'مهمة',
      meta: '25 دقيقة',
      progress: 0.5,
      isRunning: true,
      currentGoalId: 'g1',
      goals: const [
        DesktopTimerGoal(id: 'g1', label: 'هدف أول'),
      ],
      onGoalChanged: picked.add,
    )));

    await tester.tap(find.text('هدف أول'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بدون هدف').last);
    await tester.pumpAndSettle();
    expect(picked, [null]);

    // The host rebuilds the card with no goal; do the same here. The chip now
    // reads «بدون هدف», and the menu can still pick a goal again.
    await tester.pumpWidget(_host(DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '08:12',
      taskName: 'مهمة',
      meta: '25 دقيقة',
      progress: 0.5,
      isRunning: true,
      goals: const [
        DesktopTimerGoal(id: 'g1', label: 'هدف أول'),
      ],
      onGoalChanged: picked.add,
    )));
    expect(find.text('بدون هدف'), findsOneWidget);

    await tester.tap(find.text('بدون هدف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('هدف أول').last);
    await tester.pumpAndSettle();

    expect(picked, [null, 'g1']);
  });

  testWidgets('the step dots mark where in the session we are', (tester) async {
    await tester.pumpWidget(_host(const DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '08:12',
      taskName: 'مهمة',
      meta: '25 دقيقة',
      progress: 0.5,
      isRunning: true,
      stepIndex: 2,
      stepCount: 4,
    )));

    // Four dots, the current one wider than the rest.
    final dots = tester
        .widgetList<Container>(find.descendant(
          of: find.byType(DesktopTimerCard),
          matching: find.byType(Container),
        ))
        .where((c) => c.constraints?.maxHeight == 4)
        .toList();
    expect(dots, hasLength(4));
  });

  testWidgets('renders the count-up past zero and never 00:00 while running',
      (tester) async {
    await tester.pumpWidget(_host(const DesktopTimerCard(
      phaseLabel: 'جلسة تركيز',
      sessionLabel: null,
      remaining: '+04:31',
      clockLabel: 'إضافي',
      taskName: 'العمل على أهم مهمة اليوم',
      meta: '50 دقيقة',
      progress: 1,
      isRunning: true,
    )));

    expect(find.text('+04:31'), findsOneWidget);
    expect(find.text('00:00'), findsNothing);
    // The ring's caption says which way the number reads.
    expect(find.text('إضافي'), findsOneWidget);
    expect(find.text('متبقي'), findsNothing);
  });
}
