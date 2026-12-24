import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/widgets/checkin_sheet.dart';

/// The mood is optional, so the sheet has to make picking one obvious and one
/// tap while leaving skipping as a real path with no nag.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.windows(),
    );
  });

  tearDown(AppDependencies.resetForTest);

  Future<List<JournalEntry>> pumpSheet(
    WidgetTester tester, {
    JournalEntry? existing,
  }) async {
    final saved = <JournalEntry>[];
    // The sheet is taller than the default 800x600 surface; give it room so
    // the chips and the save button are really on screen.
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CheckinSheet(
            initialHour: 9,
            dateKey: '2026-01-05',
            goals: const [],
            existingEntry: existing,
            onSave: saved.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return saved;
  }

  testWidgets('one tap picks a mood', (tester) async {
    final saved = await pumpSheet(tester);

    await tester.enterText(find.byType(TextField), 'ذاكرت فصل جديد');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mood_chip_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ في الجورنال'));
    await tester.pumpAndSettle();

    expect(saved.single.mood, '🔥');
    expect(saved.single.focusScore, 4);
  });

  testWidgets('a second tap on the chosen mood clears it', (tester) async {
    final saved = await pumpSheet(
      tester,
      existing: JournalEntry(
        id: 'e1',
        date: '2026-01-05',
        hour: 9,
        text: 'قديم',
        category: 'عمل',
        mood: '🔥',
        updatedAt: 1,
      ),
    );

    // Clearing is the same gesture that set it: skipping stays a real path.
    await tester.tap(find.byKey(const ValueKey('mood_chip_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ في الجورنال'));
    await tester.pumpAndSettle();

    expect(saved.single.mood, isNull);
    expect(saved.single.focusScore, isNull);
  });

  testWidgets('saving without touching a mood saves no mood', (tester) async {
    final saved = await pumpSheet(tester);

    // No feeling words in this text, so nothing auto-fills a mood either.
    await tester.enterText(find.byType(TextField), 'شغل مكتبي');
    await tester.tap(find.text('حفظ في الجورنال'));
    await tester.pumpAndSettle();

    expect(saved.single.mood, isNull);
    expect(saved.single.focusScore, isNull);
    // The entry is still complete: text, category and the real time it was
    // logged.
    expect(saved.single.text, 'شغل مكتبي');
    expect(saved.single.observedAt, isNotNull);
  });

  testWidgets('an existing entry keeps the mood it was saved with', (
    tester,
  ) async {
    final saved = await pumpSheet(
      tester,
      existing: JournalEntry(
        id: 'e1',
        date: '2026-01-05',
        hour: 9,
        text: 'قديم',
        category: 'عمل',
        mood: '😐',
        updatedAt: 1,
      ),
    );

    await tester.tap(find.text('حفظ في الجورنال'));
    await tester.pumpAndSettle();

    expect(saved.single.mood, '😐');
  });
}
