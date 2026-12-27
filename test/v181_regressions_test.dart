import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/main_shell.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/home/home_cinema_view.dart';
import 'package:saaty_journal/screens/onboarding_screen.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/state/pomodoro_timer.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/clock_pill.dart';
import 'package:saaty_journal/widgets/desktop/desktop_sidebar.dart';
import 'package:saaty_journal/widgets/desktop/desktop_title_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Pomodoro duration stays synced with settings', () {
    test('PomodoroTimer default matches AppSettings focusMinutes default', () {
      final timer = PomodoroTimer();
      final expected = AppSettings().focusMinutes * 60;
      expect(timer.sessionTotalSec, expected);
      expect(timer.remainingSec, expected);
    });

    test('AppController.init aligns idle timer with saved focusMinutes', () async {
      final settingsStore = InMemorySettingsStore();
      await settingsStore.saveSettings(AppSettings(focusMinutes: 25));
      final controller = AppController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.android(),
          data: InMemoryAppDataStore(),
          settings: settingsStore,
          reminders: RecordingReminderGateway(),
          haptics: NoopHapticsGateway(),
          sound: NoopSoundGateway(),
        ),
      );
      addTearDown(controller.dispose);

      await controller.init(awaitContent: true);

      expect(controller.timer.sessionTotalSec, 25 * 60);
      expect(controller.timer.remainingSec, 25 * 60);
    });

    test('updateSettings updates idle timer length immediately', () async {
      final controller = AppController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.windows(),
          data: InMemoryAppDataStore(),
          settings: InMemorySettingsStore(),
          reminders: RecordingReminderGateway(),
          haptics: NoopHapticsGateway(),
          sound: NoopSoundGateway(),
        ),
      );
      addTearDown(controller.dispose);

      await controller.init(awaitContent: true);
      expect(controller.timer.remainingSec, 50 * 60);

      await controller.updateSettings(
        controller.settings.copyWith(focusMinutes: 35),
      );
      expect(controller.timer.sessionTotalSec, 35 * 60);
      expect(controller.timer.remainingSec, 35 * 60);
    });
  });

  group('AMOLED fills wide shell while ordinary Cinema keeps sidebar', () {
    late AppController controller;

    setUp(() async {
      controller = AppController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.android(),
          data: InMemoryAppDataStore(),
          settings: InMemorySettingsStore(),
          reminders: RecordingReminderGateway(),
          haptics: NoopHapticsGateway(),
          sound: NoopSoundGateway(),
        ),
      );
      await controller.updateSettings(
        controller.settings.copyWith(tourDone: true),
      );
    });

    tearDown(() => controller.dispose());

    testWidgets('wide shell hides title bar and sidebar in AMOLED only', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => MainShell(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();

      // Ordinary cinema keeps the shell.
      controller.timer.setCinemaMode(true);
      await tester.pump();
      expect(find.byType(DesktopTitleBar), findsOneWidget);
      expect(find.byType(DesktopSidebar), findsOneWidget);
      expect(find.text('نسخة التابلت'), findsOneWidget);

      // AMOLED drops the title bar and sidebar completely.
      controller.setAodActive(true);
      await tester.pump();
      expect(find.byType(DesktopTitleBar), findsNothing);
      expect(find.byType(DesktopSidebar), findsNothing);
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.backgroundColor, Colors.black);

      // Exiting AMOLED restores the shell.
      controller.setAodActive(false);
      await tester.pump();
      expect(find.byType(DesktopTitleBar), findsOneWidget);
      expect(find.byType(DesktopSidebar), findsOneWidget);
    });
  });

  group('Tablet cinema screenshot defects', () {
    testWidgets('short tablet landscape keeps ring clear of controls row', (
      tester,
    ) async {
      // Mirrors SM-X216B landscape content area with status bar + taskbar.
      tester.view.physicalSize = const Size(1000, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(brightness: Brightness.light),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SaatyPaletteScope(
              palette: SaatyPalette.light,
              metrics: SaatyMetrics.forWidth(1280),
              child: Scaffold(
                body: HomeCinemaView(
                  remainingSec: 27 * 60 + 11,
                  phase: PomodoroPhase.focus,
                  running: true,
                  effectiveHardMode: false,
                  hardModeBroken: false,
                  oledAodMode: false,
                  focusDoneInCycle: 0,
                  phaseTotalSec: 50 * 60,
                  taskText: 'العمل على أهم مهمة اليوم',
                  selectedGoal: null,
                  selectedMilestone: null,
                  settings: AppSettings(),
                  showClockAndBattery: true,
                  doubleTapToAmoled: true,
                  clockPill: ClockPill(
                    time: DateTime(2026, 12, 26, 0, 17),
                    batteryPercent: 98,
                  ),
                  aodView: const SizedBox.shrink(),
                  onSetOledAodMode: (_) {},
                  onNotifyFloatingTimer: () {},
                  onRequestStopOrPause: () {},
                  onOpenGoalMilestonePicker: () {},
                  canSplitSession: false,
                  segmentMinutes: 0,
                  onSwitchSubtask: () {},
                  onCompleteSubtaskAndSwitch: () {},
                  onReset: () {},
                  onEndSession: () {},
                  endLabel: 'إنهاء الجلسة',
                  onSaveSession: () {},
                  onMinimizeTimer: null,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final ring = tester.getRect(find.byType(CircularProgressIndicator));
      final pauseBtn = tester.getRect(find.text('إيقاف مؤقت'));
      expect(
        ring.bottom,
        lessThan(pauseBtn.top),
        reason: 'the timer ring must never overlap the controls row',
      );
    });

    testWidgets('ClockPill uses dark ink on the light paper palette', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(brightness: Brightness.light),
          home: SaatyPaletteScope(
            palette: SaatyPalette.light,
            metrics: SaatyMetrics.forWidth(1280),
            child: Scaffold(
              body: ClockPill(
                time: DateTime(2026, 12, 26, 0, 17),
                batteryPercent: 98,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final clockText = tester.widget<Text>(find.text('00:17'));
      expect(clockText.style?.color, SaatyPalette.light.inkPrimary);
    });

    testWidgets('DesktopTitleBar keeps right padding next to app name', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(brightness: Brightness.light),
          home: SaatyPaletteScope(
            palette: SaatyPalette.light,
            metrics: SaatyMetrics.forWidth(1280),
            child: const Scaffold(
              body: DesktopTitleBar(
                title: 'الرئيسية',
                streakDays: 0,
                showWindowControls: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final bar = tester.getRect(find.byType(DesktopTitleBar));
      final brand = tester.getRect(find.text('ساعتي'));
      expect(
        bar.right - brand.right,
        greaterThanOrEqualTo(12),
        reason: 'the app name must not touch the right edge in RTL',
      );
    });
  });

  group('Onboarding draft survives recreation', () {
    testWidgets('restores step and name after widget rebuild/recreate', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OnboardingScreen(
              key: const ValueKey('first'),
              initialSettings: AppSettings(),
              onCompleted: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.enterText(find.byType(TextField).first, 'أحمد');
      await tester.tap(find.text('التالي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('خطوة 2 من 4'), findsOneWidget);

      // Recreate with a new key (simulating Activity kill during browser OAuth).
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OnboardingScreen(
              key: const ValueKey('recreated'),
              initialSettings: AppSettings(),
              onCompleted: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('خطوة 2 من 4'), findsOneWidget);
      await tester.tap(find.text('السابق'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('أحمد'), findsOneWidget);
    });
  });
}
