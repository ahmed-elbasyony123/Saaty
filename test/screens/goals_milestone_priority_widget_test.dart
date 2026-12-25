import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/goals_screen.dart';
import 'package:saaty_journal/screens/home/goal_milestone_picker_modal.dart';

/// The two places a subtask priority is visible (#100): the row on the goals
/// screen, and the timer's subtask picker.
void main() {
  Goal goalWith(List<GoalMilestone> milestones) => Goal(
        id: 'g1',
        title: 'إطلاق التطبيق',
        category: 'عمل',
        targetHours: 2,
        milestones: milestones,
      );

  Widget goalsScreen({
    required List<Goal> goals,
    void Function(String, String, int?)? onSetPriority,
  }) =>
      MaterialApp(
        home: GoalsScreen(
          goals: goals,
          onSaveGoal: (_) {},
          onDeleteGoal: (_) {},
          onToggleMilestone: (_, __, ___) {},
          onAddHour: (_) {},
          onFocusGoal: (_) {},
          onReorderMilestones: (_, __, ___) {},
          onSetMilestonePriority: onSetPriority,
        ),
      );

  testWidgets('a ranked subtask wears P2 and an unranked one wears no P chip',
      (tester) async {
    await tester.pumpWidget(goalsScreen(
      goals: [
        goalWith([
          GoalMilestone(id: 'm1', goalId: 'g1', text: 'أول خطوة'),
          GoalMilestone(id: 'm2', goalId: 'g1', text: 'تاني خطوة', priority: 2),
        ]),
      ],
    ));
    await tester.pump();

    expect(find.text('P2'), findsOneWidget);
    expect(find.text('P1'), findsNothing);
    expect(find.text('P3'), findsNothing);
    expect(find.text('P4'), findsNothing);
    // The unranked row offers the control instead of a rank.
    expect(find.byIcon(Icons.flag_outlined), findsOneWidget);
  });

  testWidgets('one tap on the row opens the five states and picks one',
      (tester) async {
    final calls = <List<Object?>>[];
    await tester.pumpWidget(goalsScreen(
      goals: [
        goalWith([GoalMilestone(id: 'm1', goalId: 'g1', text: 'أول خطوة')]),
      ],
      onSetPriority: (goalId, milestoneId, priority) =>
          calls.add([goalId, milestoneId, priority]),
    ));
    await tester.pump();

    await tester.tap(find.byIcon(Icons.flag_outlined));
    await tester.pumpAndSettle();

    // Five states, no Eisenhower naming.
    expect(find.text('أولوية 1'), findsOneWidget);
    expect(find.text('أولوية 2'), findsOneWidget);
    expect(find.text('أولوية 3'), findsOneWidget);
    expect(find.text('أولوية 4'), findsOneWidget);
    expect(find.text('بدون أولوية'), findsOneWidget);

    await tester.tap(find.text('أولوية 1'));
    await tester.pumpAndSettle();

    expect(calls, [
      ['g1', 'm1', 1],
    ]);
  });

  testWidgets('the same control clears a rank back to none', (tester) async {
    final calls = <List<Object?>>[];
    await tester.pumpWidget(goalsScreen(
      goals: [
        goalWith([
          GoalMilestone(id: 'm2', goalId: 'g1', text: 'تاني خطوة', priority: 2),
        ]),
      ],
      onSetPriority: (goalId, milestoneId, priority) =>
          calls.add([goalId, milestoneId, priority]),
    ));
    await tester.pump();

    await tester.tap(find.text('P2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بدون أولوية'));
    await tester.pumpAndSettle();

    // Null, not P4: clearing is its own state.
    expect(calls, [
      ['g1', 'm2', null],
    ]);
  });

  testWidgets('the chip, the spent pill and a long name fit a phone row',
      (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(goalsScreen(
      goals: [
        goalWith([
          GoalMilestone(
            id: 'm1',
            goalId: 'g1',
            text: 'مراجعة الفصل الثالث من مشروع التخرج بالكامل',
            priority: 1,
            spentMinutes: 135,
          ),
        ]),
      ],
      onSetPriority: (_, __, ___) {},
    ));
    await tester.pump();

    // A row that overflows throws in a widget test; this is the narrowest
    // phone width the app ships to.
    expect(tester.takeException(), isNull);
    expect(find.text('P1'), findsOneWidget);
    expect(find.textContaining('⏱'), findsOneWidget);
  });

  testWidgets('the timer picker lists P1 first, unranked last, and shows the rank',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => showGoalMilestonePicker(
              context: ctx,
              goals: [
                goalWith([
                  GoalMilestone(id: 'm1', goalId: 'g1', text: 'واحد'),
                  GoalMilestone(id: 'm2', goalId: 'g1', text: 'اتنين', priority: 2),
                  GoalMilestone(id: 'm3', goalId: 'g1', text: 'تلاتة', priority: 1),
                ]),
              ],
              currentGoalId: 'g1',
              currentMilestoneId: null,
              taskController: TextEditingController(),
              onGoalChanged: (_) {},
              onMilestoneChanged: (_) {},
              onTaskChanged: (_) {},
            ),
            child: const Text('افتح'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    // Tree order inside the chip Wrap is the order the user reads: the whole
    // goal first, then P1, P2, and the unranked subtask last with no badge.
    final labels = tester
        .widgetList<Text>(find.descendant(
          of: find.byType(Wrap),
          matching: find.byType(Text),
        ))
        .map((t) => t.data)
        .toList();
    expect(labels, [
      'الهدف بالكامل',
      'P1',
      'تلاتة',
      'P2',
      'اتنين',
      'واحد',
    ]);
  });
}
