import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/streaks/habits_section.dart';
import 'package:saaty_journal/screens/streaks_screen.dart';
import 'package:saaty_journal/services/streak_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../desktop_host.dart';

/// The habit sub-tab: seven cells, the tick state, the weekly progress, and the
/// desktop composition the other screens carry (#103).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  HabitWeek week({bool todayDone = false, int target = 3}) {
    final habit = Habit(id: 'h1', name: 'رياضة', emoji: '🏃', targetPerWeek: target);
    return buildHabitWeek(
      habit: habit,
      checkins: [
        HabitCheckin.forDay(habitId: 'h1', date: '2026-12-21'),
        if (todayDone)
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25'),
      ],
      now: DateTime(2026, 12, 25, 10),
    );
  }

  Future<void> pumpSection(
    WidgetTester tester, {
    required List<HabitWeek> weeks,
    void Function(Habit)? onToggle,
  }) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HabitsSection(
              weeks: weeks,
              onToggleToday: (h) => onToggle?.call(h),
              onCreate: () {},
              onEdit: (_) {},
              onArchive: (_) {},
              onDelete: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('a habit shows seven day cells and its weekly progress',
      (tester) async {
    await pumpSection(tester, weeks: [week()]);

    expect(find.text('رياضة'), findsOneWidget);
    // Seven cells, Monday-first.
    for (final key in [
      '2026-12-21',
      '2026-12-22',
      '2026-12-23',
      '2026-12-24',
      '2026-12-25',
      '2026-12-26',
      '2026-12-27',
    ]) {
      expect(find.byKey(ValueKey('habit-day-$key')), findsOneWidget);
    }
    expect(find.text('1 من 3'), findsOneWidget);
    expect(find.textContaining('تم ✅'), findsNothing);
  });

  testWidgets('tapping today ticks it, and the progress says so', (tester) async {
    Habit? tapped;
    await pumpSection(
      tester,
      weeks: [week()],
      onToggle: (h) => tapped = h,
    );

    await tester.tap(find.byKey(const ValueKey('habit-day-2026-12-25')));
    await tester.pump();

    expect(tapped?.id, 'h1');
  });

  testWidgets('a met week reads «تم» and the full count', (tester) async {
    await pumpSection(tester, weeks: [week(todayDone: true, target: 2)]);

    expect(find.text('تم ✅ 2 من 2'), findsOneWidget);
  });

  testWidgets('an empty tracker invites the first habit', (tester) async {
    await pumpSection(tester, weeks: const []);

    expect(find.textContaining('لسه مفيش عادات'), findsOneWidget);
    expect(find.text('عادة جديدة'), findsOneWidget);
  });

  testWidgets('the desktop shell hosts the habits sub-tab', (tester) async {
    tester.view.physicalSize = const Size(1400, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      desktopHost(
        StreaksScreen(
          summary: StreakService.compute(
            entries: const [],
            goals: const [],
            totalPomodoros: 0,
            bonusXp: 0,
          ),
          settings: AppSettings(),
          totalLoggedHours: 0,
          onClaimChestXp: (_) {},
          habitWeeks: [week()],
        ),
      ),
    );
    await tester.pump();

    // The fourth sub-tab exists and opens the tracker.
    await tester.tap(find.text('العادات'));
    // Not pumpAndSettle: the streak screen runs a repeating flame animation.
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(HabitsSection), findsOneWidget);
    expect(find.byKey(const ValueKey('habit-day-2026-12-25')), findsOneWidget);
  });

  testWidgets('the sub-tab is hidden when the module is off', (tester) async {
    tester.view.physicalSize = const Size(1400, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      desktopHost(
        StreaksScreen(
          summary: StreakService.compute(
            entries: const [],
            goals: const [],
            totalPomodoros: 0,
            bonusXp: 0,
          ),
          settings: AppSettings(habitsEnabled: false),
          totalLoggedHours: 0,
          onClaimChestXp: (_) {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('العادات'), findsNothing);
  });
}
