import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/home_screen.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_home_grid.dart';
import 'package:saaty_journal/widgets/desktop/desktop_home_widgets.dart';
import 'package:saaty_journal/widgets/desktop/desktop_timer_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The desktop home composition, as the approved mockup fixes it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppController controller;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    controller = AppController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: InMemoryAppDataStore(),
        settings: InMemorySettingsStore(),
      ),
    );
  });

  tearDown(() => controller.dispose());

  Widget host({bool desktop = true}) {
    final home = HomeScreen(
      controller: controller.timer,
      settings: controller.settings,
      entries: const <JournalEntry>[],
      goals: const <Goal>[],
      todayCalendarEvents: const <CalendarEventItem>[],
      currentTask: 'العمل على أهم مهمة اليوم',
      currentGoalId: null,
      currentMilestoneId: null,
      focusMinutesToday: 222,
      pomodorosToday: 7,
      currentStreak: 12,
      cinemaMode: false,
      onTaskChanged: (_) {},
      onGoalChanged: (_) {},
      onOpenCheckin: ({dateKey, hour, prefillText, prefillGoalId}) {},
      onTestReminder: () {},
    );
    return MaterialApp(
      theme: buildDesktopTheme(brightness: Brightness.dark),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: desktop
            ? SaatyPaletteScope(
                palette: SaatyPalette.dark,
                metrics: SaatyMetrics.forWidth(1400),
                child: Scaffold(body: home),
              )
            : Scaffold(body: home),
      ),
    );
  }

  testWidgets('inside the shell it draws the mockup composition',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host());
    await tester.pump();

    expect(find.byType(DesktopHomeGrid), findsOneWidget);
    expect(find.byType(DesktopTimerCard), findsOneWidget);
    expect(find.byType(DesktopStatCard), findsNWidgets(4));
    expect(find.byType(DesktopTimelineRow), findsWidgets);

    // The four stat cards carry the real figures.
    expect(find.text('3:42'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    // Energy has no reading, so it shows an empty state, never a number.
    expect(find.text('—'), findsOneWidget);
    expect(find.text(DesktopStatCard.emptyLabel), findsOneWidget);
  });

  testWidgets('outside the shell it keeps the mobile layout', (tester) async {
    await tester.pumpWidget(host(desktop: false));
    await tester.pump();

    expect(find.byType(DesktopHomeGrid), findsNothing);
    expect(find.byType(DesktopTimerCard), findsNothing);
  });
}
