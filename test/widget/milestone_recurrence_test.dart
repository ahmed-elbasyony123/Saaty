import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/widgets/milestone_recurrence.dart';

/// The repeat control on a subtask row (#102): the chip says what the rule is,
/// the picker is where it is set, and backing out of the picker changes
/// nothing.
void main() {
  Future<void> pumpChip(
    WidgetTester tester, {
    RecurrenceRule? rule,
    ValueChanged<RecurrenceRule?>? onChanged,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: MilestoneRecurrenceChip(
              recurrence: rule,
              onChanged: onChanged,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('a subtask with no rule shows the repeat icon, not a period',
      (tester) async {
    await pumpChip(tester, onChanged: (_) {});

    expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);
    expect(find.text('يومي'), findsNothing);
  });

  testWidgets('a rule shows its short form on the row', (tester) async {
    await pumpChip(
      tester,
      rule: RecurrenceRule.weekly([1]),
      onChanged: (_) {},
    );

    expect(find.text('كل الاثنين'), findsOneWidget);
  });

  testWidgets('tapping the chip opens the picker and saving is the write',
      (tester) async {
    RecurrenceRule? picked;
    await pumpChip(tester, onChanged: (rule) => picked = rule);

    await tester.tap(find.byIcon(Icons.repeat_rounded));
    await tester.pumpAndSettle();

    expect(find.text('تكرار المهمة'), findsOneWidget);
    await tester.tap(find.text('كل يوم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(picked, RecurrenceRule.daily);
  });

  testWidgets('backing out of the picker clears nothing', (tester) async {
    var calls = 0;
    await pumpChip(
      tester,
      rule: RecurrenceRule.daily,
      onChanged: (_) => calls++,
    );

    await tester.tap(find.text('يومي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(calls, 0);
  });

  testWidgets('a weekly rule with no weekday cannot be saved', (tester) async {
    await pumpChip(tester, onChanged: (_) {});

    await tester.tap(find.byIcon(Icons.repeat_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أسبوعي'));
    await tester.pumpAndSettle();

    expect(find.text('اختار يوم واحد على الأقل'), findsOneWidget);
    final save = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'حفظ'),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('the picker clears a rule', (tester) async {
    RecurrenceRule? picked = RecurrenceRule.daily;
    await pumpChip(
      tester,
      rule: RecurrenceRule.daily,
      onChanged: (rule) => picked = rule,
    );

    await tester.tap(find.text('يومي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بدون تكرار'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(picked, isNull);
  });

  testWidgets('the timer picker badge only shows a rule that exists',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              MilestoneRecurrenceBadge(recurrence: null),
              MilestoneRecurrenceBadge(recurrence: RecurrenceRule.daily),
            ],
          ),
        ),
      ),
    );

    expect(find.text('يومي'), findsOneWidget);
    expect(find.byType(Container), findsOneWidget);
  });

  testWidgets('the picker offers a month interval', (tester) async {
    RecurrenceRule? picked;
    await pumpChip(tester, onChanged: (rule) => picked = rule);

    await tester.tap(find.byIcon(Icons.repeat_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كل عدد شهور'));
    await tester.pumpAndSettle();
    // The default is every two months, which is the phrase that regressed.
    expect(find.text('كل شهرين'), findsOneWidget);
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(picked, RecurrenceRule.everyNMonths(2));
  });
}
