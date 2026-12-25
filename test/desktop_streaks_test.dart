import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/streaks/streak_hero_banner.dart';
import 'package:saaty_journal/screens/streaks_screen.dart';
import 'package:saaty_journal/services/streak_service.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_grid.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desktop_host.dart';

StreakSummary _summary() => StreakSummary(
  currentStreak: 12,
  longestStreak: 30,
  totalXp: 4200,
  weeklyXp: 320,
  leagueName: 'الدوري الفضي',
  leagueEmoji: '🥈',
  last7DaysCompleted: const [true, true, false, true, true, true, true],
  last7DaysLabels: const ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget screen() => StreaksScreen(
    summary: _summary(),
    settings: AppSettings(),
    totalLoggedHours: 42,
    onClaimChestXp: (_) {},
  );

  testWidgets('the streak tab lays the hero and the league on the grid',
      (tester) async {
    useDesktopWindow(tester);
    await tester.pumpWidget(desktopHost(screen()));
    await tester.pump();

    // The three sub-tabs live on the title line, not in a second header.
    expect(find.text('السلسلة'), findsWidgets);
    expect(find.byType(SegmentedButton<int>), findsOneWidget);
    expect(find.byType(DesktopGridRow), findsWidgets);

    final rows = find.byType(DesktopGridRow);
    final firstRow = tester.getRect(rows.first);
    expect(
      firstRow.width,
      lessThanOrEqualTo(SaatyMetrics.forWidth(1400).contentMaxWidth + 0.5),
    );
    // The hero takes seven twelfths, the league beside it five.
    final hero = tester.getRect(
      find.descendant(
        of: rows.first,
        matching: find.byType(StreakHeroBanner),
      ),
    );
    final cellWidth =
        (firstRow.width - SaatyMetrics.gridGutter) * 7 / SaatyMetrics.gridColumns;
    expect(hero.width, closeTo(cellWidth, 1));
  });
}
