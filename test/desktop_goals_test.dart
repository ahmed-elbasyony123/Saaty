import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/goals_screen.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_grid.dart';

import 'desktop_host.dart';

void main() {
  Widget screen() => GoalsScreen(
    goals: [
      Goal(id: 'g1', title: 'هدف أول', category: 'دراسة', targetHours: 10),
      Goal(id: 'g2', title: 'هدف ثاني', category: 'عمل', targetHours: 4),
    ],
    onSaveGoal: (_) {},
    onDeleteGoal: (_) {},
    onToggleMilestone: (_, __, ___) {},
    onAddHour: (_) {},
    onFocusGoal: (_) {},
    onReorderMilestones: (_, __, ___) {},
  );

  testWidgets('goals sit two to a grid row and the shell hosts the screen',
      (tester) async {
    await tester.pumpWidget(desktopHost(screen()));
    await tester.pump();

    // The shell draws the header: the screen brings no AppBar of its own.
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(DesktopGridFlow), findsOneWidget);

    final flow = tester.getRect(find.byType(DesktopGridFlow));
    expect(
      flow.width,
      lessThanOrEqualTo(SaatyMetrics.forWidth(1400).contentMaxWidth + 0.5),
    );

    final cards = find.byType(DesktopCard);
    expect(cards, findsNWidgets(2));
    final expectedCell = (flow.width - SaatyMetrics.gridGutter) / 2;
    expect(tester.getRect(cards.first).width, closeTo(expectedCell, 1));
  });
}
