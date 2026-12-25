import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/goals_screen.dart';

/// Characterization seam over the goal card's deadline line: a deadline is a
/// calendar date, so a goal due today is due, not late (#99).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpGoals(WidgetTester tester, List<Goal> goals) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: GoalsScreen(
          goals: goals,
          onSaveGoal: (_) {},
          onDeleteGoal: (_) {},
          onToggleMilestone: (_, __, ___) {},
          onAddHour: (_) {},
          onFocusGoal: (_) {},
          onReorderMilestones: (_, __, ___) {},
        ),
      ),
    );
    await tester.pump();
  }

  Goal goalDue(String dateKey) => Goal(
        id: 'g1',
        title: 'هدف',
        category: 'عمل',
        targetHours: 10,
        loggedMinutes: 120,
        deadline: dateKey,
      );

  testWidgets('a goal due today is not rendered as passed', (tester) async {
    final today = formatDateKey(DateTime.now());

    await pumpGoals(tester, [goalDue(today)]);

    expect(find.textContaining('انتهى الموعد النهائي'), findsNothing);
    expect(find.text('الموعد النهائي: $today'), findsOneWidget);
  });

  testWidgets('a goal whose date is behind is rendered as passed',
      (tester) async {
    final yesterday =
        formatDateKey(DateTime.now().subtract(const Duration(days: 1)));

    await pumpGoals(tester, [goalDue(yesterday)]);

    expect(
      find.text('انتهى الموعد النهائي: $yesterday'),
      findsOneWidget,
    );
  });

  testWidgets('a goal due tomorrow is not rendered as passed', (tester) async {
    final tomorrow = formatDateKey(DateTime.now().add(const Duration(days: 1)));

    await pumpGoals(tester, [goalDue(tomorrow)]);

    expect(find.textContaining('انتهى الموعد النهائي'), findsNothing);
  });
}
