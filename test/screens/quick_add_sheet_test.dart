import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/arabic_quick_add_parser.dart';
import 'package:saaty_journal/widgets/quick_add_sheet.dart';

/// The quick add's live preview (#104): chips appear as the text changes, each
/// one is removable with its ×, and what survives reaches the save callback.
void main() {
  final now = DateTime(2026, 12, 24, 14, 30); // a Thursday

  Goal goal() => Goal(
        id: 'g1',
        title: 'إطلاق التطبيق',
        category: 'عمل',
        targetHours: 20,
      );

  Widget sheet({
    required Future<void> Function(QuickAddDraft) onSave,
    String initialText = '',
  }) =>
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: QuickAddSheet(
              goals: [goal()],
              now: now,
              enableVoice: false,
              initialText: initialText,
              parser: const ArabicQuickAddParser(),
              onSave: onSave,
            ),
          ),
        ),
      );

  testWidgets('chips appear as the text is typed, with no save pressed',
      (tester) async {
    await tester.pumpWidget(sheet(onSave: (_) async {}));

    await tester.enterText(
      find.byKey(const ValueKey('quick-add-field')),
      'مراجعة الفصل التاني بكرة 5 العصر',
    );
    await tester.pump();

    expect(find.text('بكرة'), findsOneWidget);
    expect(find.text('5 العصر'), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-add-chip-recurrence')), findsNothing);
  });

  testWidgets('the × removes one chip and the rest survives to save',
      (tester) async {
    QuickAddDraft? saved;
    await tester.pumpWidget(sheet(
      onSave: (draft) async => saved = draft,
      initialText: 'مراجعة الفصل بكرة 5 العصر',
    ));
    await tester.pump();

    // Drop the date, keep the time.
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('quick-add-chip-date')),
        matching: find.byIcon(Icons.close),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-add-chip-date')), findsNothing);
    expect(find.text('5 العصر'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('quick-add-save')));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.title, 'مراجعة الفصل');
    expect(saved!.date, isNull);
    expect(saved!.time, '17:00');
    expect(saved!.recurrence, isNull);
  });

  testWidgets('re-typing a dismissed phrase brings its chip back',
      (tester) async {
    await tester.pumpWidget(sheet(
      onSave: (_) async {},
      initialText: 'مهمة بكرة',
    ));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('quick-add-chip-date')),
        matching: find.text('بكرة'),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('quick-add-chip-date')),
        matching: find.byIcon(Icons.close),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-add-chip-date')), findsNothing);

    // Change the phrase and bring it back: a dismissal belongs to that phrase.
    await tester.enterText(find.byKey(const ValueKey('quick-add-field')), 'مهمة');
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('quick-add-field')),
      'مهمة بكرة',
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('quick-add-chip-date')),
        matching: find.text('بكرة'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a recurrence chip is a rule, and it reaches the save',
      (tester) async {
    QuickAddDraft? saved;
    await tester.pumpWidget(sheet(
      onSave: (draft) async => saved = draft,
      initialText: 'تمرين كل يوم الصبح',
    ));
    await tester.pump();

    expect(find.text('كل يوم'), findsOneWidget);
    // «الصبح» with no hour stays in the title: no time chip was invented.
    expect(find.byKey(const ValueKey('quick-add-chip-time')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('quick-add-save')));
    await tester.pumpAndSettle();

    expect(saved!.title, 'تمرين الصبح');
    expect(saved!.recurrence, RecurrenceRule.daily);
    expect(saved!.time, isNull);
  });

  testWidgets('an empty title refuses to save', (tester) async {
    var saves = 0;
    await tester.pumpWidget(sheet(
      onSave: (_) async => saves++,
      initialText: 'بكرة',
    ));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('quick-add-save')));
    await tester.pumpAndSettle();

    expect(saves, 0);
    expect(find.text('اكتب اسم المهمة الأول'), findsOneWidget);
  });

  testWidgets('tapping a chip opens its picker', (tester) async {
    await tester.pumpWidget(sheet(
      onSave: (_) async {},
      initialText: 'مهمة بكرة',
    ));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('quick-add-chip-date')));
    await tester.pumpAndSettle();

    // The same date picker the goal dialog uses.
    expect(find.text('تاريخ المهمة'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(find.text('تاريخ المهمة'), findsNothing);
  });

  testWidgets('the chip row fits 320 dp without overflowing', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(sheet(
      onSave: (_) async {},
      initialText: 'مراجعة الفصل التاني من مشروع التخرج بكرة 5 العصر كل أسبوع',
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('quick-add-chips')), findsOneWidget);
  });

  testWidgets('quick action bar sets tomorrow and + أخرى keeps sheet open',
      (tester) async {
    final saved = <QuickAddDraft>[];
    await tester.pumpWidget(sheet(
      onSave: (draft) async => saved.add(draft),
    ));

    await tester.enterText(
      find.byKey(const ValueKey('quick-add-field')),
      'مراجعة المحاضرة P1',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('quick-add-chip-priority')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('quick-add-action-tomorrow')));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('quick-add-save-another')));
    await tester.pumpAndSettle();

    expect(saved.length, 1);
    expect(saved.first.title, 'مراجعة المحاضرة');
    expect(saved.first.date, '2026-12-25');
    expect(saved.first.priority, 1);
    // Sheet stays open with cleared input and confirmation badge.
    expect(find.byKey(const ValueKey('quick-add-field')), findsOneWidget);
    expect(find.text('تمت الإضافة ✓'), findsOneWidget);
  });
}
