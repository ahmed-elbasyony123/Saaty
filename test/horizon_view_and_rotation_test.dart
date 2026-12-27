import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/home/focus_session_chrome.dart';
import 'package:saaty_journal/screens/home/home_cinema_view.dart';
import 'package:saaty_journal/screens/home/home_flip_clock_view.dart';
import 'package:saaty_journal/screens/home/home_horizon_view.dart';
import 'package:saaty_journal/screens/home_screen.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/services/sound_service.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/saaty_flip_clock.dart';
import 'package:saaty_journal/widgets/saaty_horizon_backdrop.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrap(Widget child, {double width = 360, Brightness brightness = Brightness.light}) {
    return MaterialApp(
      theme: buildDesktopTheme(brightness: brightness),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: SaatyPaletteScope(
          palette: SaatyPalette.of(brightness),
          metrics: SaatyMetrics.forWidth(width),
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  group('HorizonTheme resolution', () {
    test('resolves all 5 themes, fallback key, and amoled dim', () {
      expect(HorizonTheme.values.length, 5);
      expect(HorizonTheme.fromKey('unknown_key'), HorizonTheme.sageDawn);
      expect(HorizonTheme.fromKey('twilight'), HorizonTheme.twilight);
      expect(HorizonTheme.fromKey('amoled_night'), HorizonTheme.amoledNight);

      for (final theme in HorizonTheme.values) {
        final palette = theme.resolve();
        expect(palette.skyTop, isNotNull);
        expect(palette.ink, isNotNull);
      }

      final normalAmoled = HorizonTheme.amoledNight.resolve(amoledDim: false);
      final dimmedAmoled = HorizonTheme.amoledNight.resolve(amoledDim: true);
      expect(normalAmoled.showStars, isTrue);
      expect(dimmedAmoled.showStars, isFalse);
      expect(dimmedAmoled.ink.a, lessThan(normalAmoled.ink.a));
    });
  });

  group('HomeHorizonView responsive layout & interactions', () {
    HomeHorizonView buildHorizon({
      bool running = true,
      HorizonTheme theme = HorizonTheme.sageDawn,
      ValueChanged<HorizonTheme>? onSelectTheme,
      FocusRotationMode rotationMode = FocusRotationMode.auto,
      bool rotatedIsLandscape = true,
      VoidCallback? onCycleRotation,
      bool autoHideEnabled = false,
      Duration autoHideDuration = const Duration(seconds: 2),
      bool animateBackdrop = false,
    }) {
      return HomeHorizonView(
        remainingSec: 20 * 60,
        phase: PomodoroPhase.focus,
        running: running,
        effectiveHardMode: false,
        hardModeBroken: false,
        focusDoneInCycle: 1,
        phaseTotalSec: 25 * 60,
        taskText: 'مراجعة الفصل الثالث',
        selectedGoal: null,
        selectedMilestone: null,
        settings: AppSettings(),
        horizonTheme: theme,
        onSelectHorizonTheme: onSelectTheme ?? (_) {},
        onSwitchToFlipClock: () {},
        onExitHorizonView: () {},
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
        rotationMode: rotationMode,
        rotatedIsLandscape: rotatedIsLandscape,
        onCycleRotation: onCycleRotation,
        autoHideEnabled: autoHideEnabled,
        autoHideDuration: autoHideDuration,
        animateBackdrop: animateBackdrop,
        playOpenSound: false,
      );
    }

    for (final entry in <String, Size>{
      'phone portrait 360x780': const Size(360, 780),
      'phone landscape 780x360': const Size(780, 360),
      'desktop 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets('renders cleanly at ${entry.key}', (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrap(
            buildHorizon(
              onCycleRotation: entry.value.width < 1000 ? () {} : null,
            ),
            width: entry.value.width,
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(tester.takeException(), isNull);
        expect(find.text('20:00'), findsOneWidget);
        expect(find.byType(SaatyHorizonBackdrop), findsOneWidget);
      });
    }

    testWidgets('auto-hides chrome when running and tap reveals it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrap(
          buildHorizon(
            autoHideEnabled: true,
            autoHideDuration: const Duration(milliseconds: 500),
          ),
          width: 390,
        ),
      );
      await tester.pump();

      AnimatedOpacity topChrome() => tester.widget<AnimatedOpacity>(
            find.byKey(const Key('horizon_top_chrome')),
          );

      expect(topChrome().opacity, 1.0);

      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 50));
      expect(topChrome().opacity, 0.0);

      await tester.tapAt(const Offset(195, 422));
      await tester.pump();
      expect(topChrome().opacity, 1.0);
    });

    testWidgets('palette swatch updates theme and amoledNight uses OledBurnInShift', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      HorizonTheme active = HorizonTheme.sageDawn;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return wrap(
              buildHorizon(
                theme: active,
                onSelectTheme: (t) => setState(() => active = t),
              ),
              width: 390,
            );
          },
        ),
      );
      await tester.pump();

      expect(find.byType(OledBurnInShift), findsNothing);

      await tester.tap(find.byKey(const Key('horizon_palette_btn')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('horizon_theme_amoled_night')));
      await tester.pump();

      expect(active, HorizonTheme.amoledNight);
      expect(find.byType(OledBurnInShift), findsOneWidget);
    });
  });

  group('3-state rotation button & status pill', () {
    testWidgets('HomeFlipClockView shows distinct icons, tooltips, and status pill', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      FocusRotationMode mode = FocusRotationMode.auto;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return wrap(
              HomeFlipClockView(
                remainingSec: 25 * 60,
                phase: PomodoroPhase.focus,
                running: false,
                effectiveHardMode: false,
                hardModeBroken: false,
                focusDoneInCycle: 0,
                phaseTotalSec: 25 * 60,
                taskText: 'مذاكرة',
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
                rotationMode: mode,
                rotatedIsLandscape: true,
                onOpenHorizonView: () {},
                onCycleRotation: () {
                  setState(() {
                    mode = switch (mode) {
                      FocusRotationMode.auto => FocusRotationMode.forceRotated,
                      FocusRotationMode.forceRotated => FocusRotationMode.locked,
                      FocusRotationMode.locked => FocusRotationMode.auto,
                    };
                  });
                },
              ),
              width: 360,
            );
          },
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final btnFinder = find.byKey(const Key('flip_clock_rotate_btn'));
      expect(btnFinder, findsOneWidget);
      expect(
        find.descendant(
          of: btnFinder,
          matching: find.byIcon(Icons.screen_rotation_rounded),
        ),
        findsOneWidget,
      );

      // Tap 1 -> forceRotated (landscape)
      await tester.tap(btnFinder);
      await tester.pump();
      expect(
        find.descendant(
          of: btnFinder,
          matching: find.byIcon(Icons.stay_current_landscape_rounded),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('focus_rotation_status_pill')), findsOneWidget);
      expect(
        find.text('تم التدوير بالعرض — اضغط مرة أخرى للقفل'),
        findsOneWidget,
      );

      // Tap 2 -> locked
      await tester.tap(btnFinder);
      await tester.pump();
      expect(
        find.descendant(
          of: btnFinder,
          matching: find.byIcon(Icons.screen_lock_rotation_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.text('تم قفل التدوير 🔒 — اضغط مجدداً للتلقائي'),
        findsOneWidget,
      );

      // Tap 3 -> auto
      await tester.tap(btnFinder);
      await tester.pump();
      expect(
        find.descendant(
          of: btnFinder,
          matching: find.byIcon(Icons.screen_rotation_rounded),
        ),
        findsOneWidget,
      );
      expect(find.text('التدوير التلقائي مفعّل'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('HomeHorizonView shows distinct icons and status pill across cycle', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      FocusRotationMode mode = FocusRotationMode.auto;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return wrap(
              HomeHorizonView(
                remainingSec: 25 * 60,
                phase: PomodoroPhase.focus,
                running: false,
                effectiveHardMode: false,
                hardModeBroken: false,
                focusDoneInCycle: 0,
                phaseTotalSec: 25 * 60,
                taskText: 'قراءة',
                selectedGoal: null,
                selectedMilestone: null,
                settings: AppSettings(),
                horizonTheme: HorizonTheme.sageDawn,
                onSelectHorizonTheme: (_) {},
                onSwitchToFlipClock: () {},
                onExitHorizonView: () {},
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
                animateBackdrop: false,
                playOpenSound: false,
                rotationMode: mode,
                rotatedIsLandscape: true,
                onCycleRotation: () {
                  setState(() {
                    mode = switch (mode) {
                      FocusRotationMode.auto => FocusRotationMode.forceRotated,
                      FocusRotationMode.forceRotated => FocusRotationMode.locked,
                      FocusRotationMode.locked => FocusRotationMode.auto,
                    };
                  });
                },
              ),
              width: 360,
            );
          },
        ),
      );
      await tester.pump();

      final btnFinder = find.byKey(const Key('horizon_rotate_btn'));
      expect(btnFinder, findsOneWidget);

      await tester.tap(btnFinder);
      await tester.pump();
      expect(
        find.descendant(
          of: btnFinder,
          matching: find.byIcon(Icons.stay_current_landscape_rounded),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('focus_rotation_status_pill')), findsOneWidget);

      await tester.tap(btnFinder);
      await tester.pump();
      expect(
        find.descendant(
          of: btnFinder,
          matching: find.byIcon(Icons.screen_lock_rotation_rounded),
        ),
        findsOneWidget,
      );

      await tester.tap(btnFinder);
      await tester.pump();
      expect(
        find.descendant(
          of: btnFinder,
          matching: find.byIcon(Icons.screen_rotation_rounded),
        ),
        findsOneWidget,
      );
    });
  });

  group('HomeCinemaView switching', () {
    testWidgets('switches between Ring, Flip Clock, and Horizon View', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      bool flip = false;
      bool horizon = false;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return wrap(
              HomeCinemaView(
                remainingSec: 25 * 60,
                phase: PomodoroPhase.focus,
                running: false,
                effectiveHardMode: false,
                hardModeBroken: false,
                oledAodMode: false,
                flipClockMode: flip,
                horizonMode: horizon,
                focusDoneInCycle: 0,
                phaseTotalSec: 25 * 60,
                taskText: 'عمل عميق',
                selectedGoal: null,
                selectedMilestone: null,
                settings: AppSettings(),
                showClockAndBattery: false,
                doubleTapToAmoled: false,
                clockPill: const SizedBox.shrink(),
                aodView: const SizedBox.shrink(),
                onSetOledAodMode: (_) {},
                onSetFlipClockMode: (v) => setState(() => flip = v),
                onSetHorizonMode: (v) => setState(() => horizon = v),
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
              ),
              width: 390,
            );
          },
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Ring -> Flip
      await tester.tap(find.byKey(const Key('flip_clock_toggle_btn')));
      await tester.pump();
      expect(find.byType(HomeFlipClockView), findsOneWidget);

      // Flip -> Horizon
      await tester.tap(find.byKey(const Key('flip_to_horizon_btn')));
      await tester.pump();
      expect(find.byType(HomeHorizonView), findsOneWidget);

      // Horizon -> Flip
      await tester.tap(find.byKey(const Key('horizon_to_flip_btn')));
      await tester.pump();
      expect(find.byType(HomeFlipClockView), findsOneWidget);

      // Flip -> Ring
      await tester.tap(find.byKey(const Key('flip_clock_toggle_btn')));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('HomeScreen end-to-end rotation & desktop Horizon', () {
    testWidgets('Android cinema mode cycles orientations and restores portrait on exit', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'saaty_pomo_flip_clock_mode': true,
      });
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final recordedOrientations = <List<String>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            final args = (call.arguments as List<dynamic>)
                .map((e) => e.toString())
                .toList();
            recordedOrientations.add(args);
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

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

      Widget buildApp(bool cinema) {
        return MaterialApp(
          theme: buildDesktopTheme(brightness: Brightness.light),
          home: Directionality(
            textDirection: TextDirection.rtl,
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
                cinemaMode: cinema,
                onTaskChanged: (_) {},
                onGoalChanged: (_) {},
                onOpenCheckin: ({dateKey, hour, prefillText, prefillGoalId}) {},
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildApp(true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final rotateBtn = find.byKey(const Key('flip_clock_rotate_btn'));
      expect(rotateBtn, findsOneWidget);

      // Tap 1: portrait -> landscape (left, right)
      await tester.tap(rotateBtn);
      await tester.pump();
      expect(
        recordedOrientations.last,
        unorderedEquals([
          'DeviceOrientation.landscapeLeft',
          'DeviceOrientation.landscapeRight',
        ]),
      );

      // Tap 2: lock landscape (left only)
      await tester.tap(rotateBtn);
      await tester.pump();
      expect(
        recordedOrientations.last,
        equals(['DeviceOrientation.landscapeLeft']),
      );

      // Tap 3: auto (all 3 unlocked)
      await tester.tap(rotateBtn);
      await tester.pump();
      expect(
        recordedOrientations.last,
        unorderedEquals([
          'DeviceOrientation.portraitUp',
          'DeviceOrientation.landscapeLeft',
          'DeviceOrientation.landscapeRight',
        ]),
      );

      // Leaving cinema mode restores portrait lock
      await tester.pumpWidget(buildApp(false));
      await tester.pump();
      expect(
        recordedOrientations.last,
        equals(['DeviceOrientation.portraitUp']),
      );
    });

    testWidgets('Windows desktop hides rotate button and opens Horizon View from card', (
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
        AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return wrap(
              HomeScreen(
                controller: controller.timer,
                settings: controller.settings,
                entries: const [],
                goals: const [],
                todayCalendarEvents: const [],
                currentTask: 'مراجعة',
                currentGoalId: null,
                focusMinutesToday: 0,
                pomodorosToday: 0,
                cinemaMode: controller.cinemaMode,
                onTaskChanged: (_) {},
                onGoalChanged: (_) {},
                onOpenCheckin: ({dateKey, hour, prefillText, prefillGoalId}) {},
              ),
              width: 1200,
            );
          },
        ),
      );
      await tester.pump();

      final desktopHorizonBtn = find.byKey(const Key('desktop_horizon_open_btn'));
      expect(desktopHorizonBtn, findsOneWidget);

      await tester.tap(desktopHorizonBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(HomeHorizonView), findsOneWidget);
      expect(find.byKey(const Key('horizon_rotate_btn')), findsNothing);
    });
  });

  group('SoundService new procedural effects', () {
    test('horizonOpen and lockClick run without throwing', () {
      expect(() => SoundService.horizonOpen(), returnsNormally);
      expect(() => SoundService.lockClick(), returnsNormally);
    });
  });
}
