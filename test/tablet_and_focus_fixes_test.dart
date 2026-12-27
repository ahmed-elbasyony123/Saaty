import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/focus_rooms_screen.dart';
import 'package:saaty_journal/screens/home/home_cinema_view.dart';
import 'package:saaty_journal/screens/home/home_flip_clock_view.dart';
import 'package:saaty_journal/screens/home_screen.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/saaty_flip_clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Compact phone HomeCinemaView spacing & header', () {
    testWidgets('ring clears pause button and phase label stays legible', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(brightness: Brightness.light),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SaatyPaletteScope(
              palette: SaatyPalette.light,
              metrics: SaatyMetrics.forWidth(360),
              child: Scaffold(
                body: HomeCinemaView(
                  remainingSec: 49 * 60 + 59,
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
                  doubleTapToAmoled: false,
                  clockPill: const SizedBox(height: 28, width: 120),
                  aodView: const SizedBox.shrink(),
                  onSetOledAodMode: (_) {},
                  onSetFlipClockMode: (_) {},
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
                  onMinimizeTimer: () {},
                  crossDeviceBanner: const SizedBox(
                    height: 40,
                    child: Center(child: Text('متابعة على جهاز آخر')),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);

      final ringRect = tester.getRect(find.byType(CircularProgressIndicator));
      final pauseBtnRect = tester.getRect(
        find.ancestor(
          of: find.text('إيقاف مؤقت'),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(
        pauseBtnRect.top - ringRect.bottom,
        greaterThanOrEqualTo(16.0),
        reason: 'timer ring must not touch or overlap the pause button',
      );

      final labelRect = tester.getRect(find.text('جلسة تركيز'));
      expect(labelRect.width, greaterThan(40));
    });
  });

  group('Portrait phone HomeFlipClockView overlap guard', () {
    testWidgets('flip clock clears rounds, subtask chip, and banner', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(brightness: Brightness.light),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SaatyPaletteScope(
              palette: SaatyPalette.light,
              metrics: SaatyMetrics.forWidth(360),
              child: Scaffold(
                body: HomeFlipClockView(
                  remainingSec: 49 * 60 + 58,
                  phase: PomodoroPhase.focus,
                  running: true,
                  effectiveHardMode: false,
                  hardModeBroken: false,
                  focusDoneInCycle: 0,
                  phaseTotalSec: 50 * 60,
                  taskText: 'العمل على أهم مهمة اليوم',
                  selectedGoal: null,
                  selectedMilestone: null,
                  settings: AppSettings(),
                  flipTheme: FlipClockTheme.app,
                  onSelectFlipTheme: (_) {},
                  onToggleAmoledTheme: () {},
                  onExitFlipClock: () {},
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
                  onMinimizeTimer: () {},
                  onNotifyFloatingTimer: () {},
                  autoHideEnabled: false,
                  crossDeviceBanner: const SizedBox(
                    height: 40,
                    child: Center(child: Text('متابعة على جهاز آخر')),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);

      final flipRect = tester.getRect(find.byType(SaatyFlipClock));
      final bottomChromeRect = tester.getRect(
        find.byKey(const Key('flip_clock_bottom_chrome')),
      );
      expect(
        bottomChromeRect.top - flipRect.bottom,
        greaterThanOrEqualTo(0.0),
        reason: 'flip clock progress bar must never overlap bottom chrome',
      );
    });
  });

  group('Tablet desktop-layout Android focus controls', () {
    Widget buildHome(
      AppController controller, {
      ValueChanged<bool>? onFlipToFocusChanged,
    }) {
      return MaterialApp(
        theme: buildDesktopTheme(brightness: Brightness.light),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SaatyPaletteScope(
            palette: SaatyPalette.light,
            metrics: SaatyMetrics.forWidth(1200),
            child: Scaffold(
              body: HomeScreen(
                controller: controller.timer,
                settings: controller.settings,
                entries: const [],
                goals: const [],
                todayCalendarEvents: const [],
                currentTask: 'مذاكرة',
                currentGoalId: null,
                focusMinutesToday: 0,
                pomodorosToday: 0,
                onTaskChanged: (_) {},
                onGoalChanged: (_) {},
                onFlipToFocusChanged: onFlipToFocusChanged,
                onOpenCheckin: ({dateKey, hour, prefillText, prefillGoalId}) {},
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('Android tablet shows Strict Mode and Flip to Focus chips', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final previousDeps = AppDependencies.current;
      final fakeDeps = AppDependencies.fake(
        capabilities: const PlatformCapabilities.android(),
        data: InMemoryAppDataStore(),
        settings: InMemorySettingsStore(),
      );
      AppDependencies.current = fakeDeps;
      addTearDown(() => AppDependencies.current = previousDeps);

      final controller = AppController(dependencies: fakeDeps);
      addTearDown(controller.dispose);

      var flipValue = false;
      await tester.pumpWidget(
        buildHome(controller, onFlipToFocusChanged: (v) => flipValue = v),
      );
      await tester.pump();

      expect(find.byKey(const Key('tablet_hard_mode_chip')), findsOneWidget);
      expect(
        find.byKey(const Key('tablet_flip_to_focus_chip')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('tablet_hard_mode_chip')));
      await tester.pump();
      expect(controller.timer.hardMode, isTrue);

      await tester.tap(find.byKey(const Key('tablet_flip_to_focus_chip')));
      await tester.pump();
      expect(flipValue, isTrue);
    });

    testWidgets('Windows desktop hides Strict Mode and Flip to Focus chips', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final previousDeps = AppDependencies.current;
      final fakeDeps = AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: InMemoryAppDataStore(),
        settings: InMemorySettingsStore(),
      );
      AppDependencies.current = fakeDeps;
      addTearDown(() => AppDependencies.current = previousDeps);

      final controller = AppController(dependencies: fakeDeps);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        buildHome(controller, onFlipToFocusChanged: (_) {}),
      );
      await tester.pump();

      expect(find.byKey(const Key('tablet_hard_mode_chip')), findsNothing);
      expect(find.byKey(const Key('tablet_flip_to_focus_chip')), findsNothing);
    });
  });

  group('FocusRoomsScreen create dialog duration picker', () {
    testWidgets('defaults to focusMinutes and lets creator pick duration', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final settings = AppSettings(
        focusMinutes: 45,
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'test-anon-key',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: FocusRoomsScreen(
              settings: settings,
              userName: 'أحمد',
              userAvatar: '🐣',
              onCompleteRoomSessionXp: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('إنشاء غرفة تركيز خاصة ومشاركتها (+30 XP)'));
      await tester.pumpAndSettle();

      expect(find.text('مدة الجلسة: 45 دقيقة'), findsOneWidget);
      expect(find.byKey(const Key('focus_room_duration_50')), findsOneWidget);
      expect(
        find.byKey(const Key('focus_room_duration_slider')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('focus_room_duration_50')));
      await tester.pump();
      expect(find.text('مدة الجلسة: 50 دقيقة'), findsOneWidget);

      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
    });
  });
}
