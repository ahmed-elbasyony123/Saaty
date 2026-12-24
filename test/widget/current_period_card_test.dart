import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform_capabilities.dart';
import 'package:saaty_journal/screens/home/home_current_period_card.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

HomeCurrentPeriodCard _card({required List<JournalEntry> entries}) =>
    HomeCurrentPeriodCard(
      settings: AppSettings(),
      caps: const PlatformCapabilities.windows(),
      hardMode: false,
      supportsHardMode: false,
      selectedGoal: null,
      selectedMilestone: null,
      taskController: TextEditingController(),
      onTaskChanged: (_) {},
      onOpenCheckin: ({hour, prefillText, prefillGoalId}) {},
      onOpenGoalMilestonePicker: () {},
      onOpenManualPomodoroSheet: () {},
      onStartPomodoro: () {},
      onHardModeChanged: (_) {},
      currentSlot: 23,
      currentSpan: 1,
      minutesLeftInSlot: 24,
      currentEntry: entries,
    );

void main() {
  testWidgets('shows the real minutes left in the current slot', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_card(entries: const [])));

    expect(find.textContaining('فاضل 24 دقيقة'), findsOneWidget);
    expect(find.textContaining('دقيقة واحدة وتخلص'), findsNothing);
  });

  testWidgets('shows the logged entry instead of the countdown when done', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        _card(
          entries: [
            JournalEntry(
              id: 'e1',
              date: '2026-12-24',
              hour: 23,
              text: 'مراجعة',
              category: 'study',
              mood: '😊',
            ),
          ],
        ),
      ),
    );

    expect(find.textContaining('مسجّلة ✓ مراجعة'), findsOneWidget);
  });
}
