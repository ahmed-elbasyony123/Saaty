import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/saaty_app.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/settings/settings_category.dart';
import 'package:saaty_journal/screens/settings/settings_category_page.dart';
import 'package:saaty_journal/screens/streaks_screen.dart';
import 'package:saaty_journal/services/streak_service.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/widgets/desktop/desktop_title_bar.dart';

void main() {
  test('desktop input theme disables filled box behind floating labels', () {
    for (final brightness in Brightness.values) {
      final theme = buildDesktopTheme(brightness: brightness);
      expect(theme.inputDecorationTheme.filled, isFalse);
      final border = theme.inputDecorationTheme.border as OutlineInputBorder;
      expect(border.gapPadding, 6);
      final enabled =
          theme.inputDecorationTheme.enabledBorder as OutlineInputBorder;
      expect(enabled.gapPadding, 6);
      final focused =
          theme.inputDecorationTheme.focusedBorder as OutlineInputBorder;
      expect(focused.gapPadding, 6);
    }
  });

  testWidgets('SettingsCategoryPage pads its ListView above bottom nav bar', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(
          size: Size(800, 1280),
          padding: EdgeInsets.only(bottom: 48),
        ),
        child: MaterialApp(
          home: _CategoryPageHost(),
        ),
      ),
    );
    final listView = tester.widget<ListView>(find.byType(ListView));
    final padding = listView.padding as EdgeInsets;
    expect(padding.bottom, 32 + 48);
  });

  testWidgets('StreaksScreen 4-segment bar fits 360px phone without breaking', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildDesktopTheme(brightness: Brightness.light),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: StreaksScreen(
              summary: StreakSummary(
                currentStreak: 3,
                longestStreak: 7,
                totalXp: 120,
                weeklyXp: 80,
                level: 2,
                currentLevelXp: 20,
                nextLevelXpRequired: 100,
                leagueName: 'الدوري البرونزي',
                leagueEmoji: '🥉',
                nextLeagueName: 'الدوري الفضي',
                xpToNextLeague: 130,
                last7DaysCompleted: const [
                  false,
                  true,
                  true,
                  false,
                  true,
                  true,
                  true,
                ],
                last7DaysLabels: const [
                  'س',
                  'ح',
                  'ن',
                  'ث',
                  'ر',
                  'خ',
                  'ج',
                ],
              ),
              settings: AppSettings(habitsEnabled: true),
              totalLoggedHours: 5,
              onClaimChestXp: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final seg = tester.widget<SegmentedButton<int>>(
      find.byType(SegmentedButton<int>),
    );
    expect(seg.showSelectedIcon, isFalse);
    expect(seg.segments.length, 4);
  });

  testWidgets('SaatyApp shows DesktopTitleBar on Windows onboarding', (
    tester,
  ) async {
    final controller = AppController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: InMemoryAppDataStore(),
        settings: InMemorySettingsStore(),
        reminders: RecordingReminderGateway(),
      ),
    );
    controller.state.loading = false;
    controller.state.settings = AppSettings(onboardingDone: false);
    addTearDown(controller.dispose);

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      SaatyApp(controller: controller, autoInitController: false),
    );
    await tester.pump();

    expect(find.byType(DesktopTitleBar), findsOneWidget);
    expect(find.byTooltip('إغلاق'), findsOneWidget);
  });
}

class _CategoryPageHost extends StatelessWidget {
  const _CategoryPageHost();

  @override
  Widget build(BuildContext context) {
    return SettingsCategoryPage(
      category: SettingsCategory.reminders,
      settings: AppSettings(),
      onSettingsChanged: (_) async {},
      builder: (_, __, ___) => const Text('إضافة وقت صمت'),
    );
  }
}
