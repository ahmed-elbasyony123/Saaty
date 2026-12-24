import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/journal_screen.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_grid.dart';

import 'desktop_host.dart';

void main() {
  Widget screen() => JournalScreen(
    settings: AppSettings(),
    entries: [
      JournalEntry(
        id: 'e1',
        date: '2026-12-24',
        hour: 9,
        text: 'مراجعة الفصل الثالث',
        category: 'دراسة',
      ),
    ],
    goals: const [],
    todayCalendarEvents: const [],
    onOpenCheckin: ({hour, existing, dateKey, prefillText}) {},
    onDeleteEntry: (_) {},
    onSyncEntryToCalendar: (_) async {},
  );

  testWidgets('the journal puts the day on the grid instead of one column',
      (tester) async {
    useDesktopWindow(tester);
    await tester.pumpWidget(desktopHost(screen()));
    await tester.pump();

    // The day controls and the search field share the title line.
    expect(find.text('الجورنال'), findsOneWidget);
    expect(find.byType(DesktopGridFlow), findsOneWidget);

    final flow = tester.getRect(find.byType(DesktopGridFlow));
    expect(
      flow.width,
      lessThanOrEqualTo(SaatyMetrics.forWidth(1400).contentMaxWidth + 0.5),
    );
    // Slots are four twelfths wide: three to a row, not a full-width band.
    final slot = find.byType(DesktopCard);
    expect(slot, findsNothing);
    final cards = find.byType(Card);
    expect(cards, findsWidgets);
    final expectedCell = (flow.width - SaatyMetrics.gridGutter * 2) / 3;
    expect(tester.getRect(cards.first).width, closeTo(expectedCell, 1));
  });
}
