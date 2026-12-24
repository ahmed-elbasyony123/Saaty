import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/streaks_screen.dart';
import 'package:saaty_journal/services/streak_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Characterization seam over `StreaksScreen`: what the split into
/// screen-private sections must keep.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late int chestXp;
  late int leagueOpened;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.android(),
    );
    chestXp = 0;
    leagueOpened = 0;
  });

  tearDown(AppDependencies.resetForTest);

  StreakSummary summary() => StreakSummary(
        currentStreak: 5,
        longestStreak: 9,
        totalXp: 1200,
        weeklyXp: 320,
        leagueName: 'البرونزي',
        leagueEmoji: '🥉',
        xpToNextLeague: 100,
        level: 4,
        currentLevelXp: 120,
        nextLevelXpRequired: 300,
        streakMultiplier: 1.2,
        last7DaysCompleted: const [true, true, false, true, true, true, false],
        last7DaysLabels: const ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'],
      );

  Future<void> pumpStreaks(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StreaksScreen(
            summary: summary(),
            settings: AppSettings(),
            totalLoggedHours: 12,
            onClaimChestXp: (xp) => chestXp += xp,
            onLeagueOpened: () => leagueOpened++,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('renders the streak tab with its sub-tab switcher',
      (tester) async {
    await pumpStreaks(tester);

    expect(find.text('السلسلة'), findsOneWidget);
    expect(find.textContaining('الإنجازات'), findsWidgets);
    expect(find.text('الدوري'), findsOneWidget);
    expect(find.text('مسار الإنجازات'), findsOneWidget);
  });

  testWidgets('switching to the league tab reports the opening',
      (tester) async {
    await pumpStreaks(tester);

    await tester.tap(find.text('الدوري'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(leagueOpened, 1);
  });

  testWidgets('switching to achievements keeps the screen on screen',
      (tester) async {
    await pumpStreaks(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(SegmentedButton<int>),
        matching: find.textContaining('الإنجازات'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(StreaksScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
