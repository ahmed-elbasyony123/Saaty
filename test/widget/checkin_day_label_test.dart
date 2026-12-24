import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/widgets/checkin_sheet.dart';

/// A check-in does not always belong to today: a session that started at 23:40
/// and a 23:00 reminder both land on yesterday when they are saved just after
/// midnight. The sheet has to say which day it is filing, so the entry never
/// moves to another day without a word.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.windows(),
    );
  });

  tearDown(AppDependencies.resetForTest);

  String dayKeyDaysAgo(int days) =>
      formatDateKey(DateTime.now().subtract(Duration(days: days)));

  Future<void> pumpSheet(WidgetTester tester, String dateKey) async {
    // The sheet is taller than the default 800x600 surface.
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CheckinSheet(
            initialHour: 23,
            dateKey: dateKey,
            goals: const [],
            onSave: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a today entry says nothing about the day', (tester) async {
    await pumpSheet(tester, dayKeyDaysAgo(0));

    expect(find.textContaining('التسجيل على'), findsNothing);
  });

  testWidgets('an entry that belongs to yesterday says so', (tester) async {
    await pumpSheet(tester, dayKeyDaysAgo(1));

    expect(find.text('التسجيل على أمس'), findsOneWidget);
  });

  testWidgets('an older entry names its day', (tester) async {
    await pumpSheet(tester, dayKeyDaysAgo(3));

    expect(find.textContaining('التسجيل على'), findsOneWidget);
    expect(find.text('التسجيل على أمس'), findsNothing);
  });

  test('the day label reads as a day, not a raw key', () {
    final at = DateTime(2026, 12, 25, 0, 10);

    expect(formatDayKeyArabic('2026-12-25', at: at), 'اليوم');
    expect(formatDayKeyArabic('2026-12-24', at: at), 'أمس');
    expect(formatDayKeyArabic('2026-12-22', at: at), 'الثلاثاء 22 ديسمبر');
  });
}
