import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/home/home_cinema_view.dart';
import 'package:saaty_journal/screens/home/home_flip_clock_view.dart';
import 'package:saaty_journal/screens/home/home_oled_aod_view.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_timer_card.dart';
import 'package:saaty_journal/widgets/saaty_flip_clock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SaatyFlipClock.parseFormatted', () {
    test('parses standard, padded, overtime, and 3-digit minutes', () {
      expect(
        SaatyFlipClock.parseFormatted('25:00'),
        (minutes: '25', seconds: '00', isOvertime: false),
      );
      expect(
        SaatyFlipClock.parseFormatted('04:09'),
        (minutes: '04', seconds: '09', isOvertime: false),
      );
      expect(
        SaatyFlipClock.parseFormatted('+04:31'),
        (minutes: '04', seconds: '31', isOvertime: true),
      );
      expect(
        SaatyFlipClock.parseFormatted('125:08'),
        (minutes: '125', seconds: '08', isOvertime: false),
      );
    });
  });

  group('FlipClockTheme', () {
    test('fromKey resolves all themes and falls back to app', () {
      for (final theme in FlipClockTheme.values) {
        expect(FlipClockTheme.fromKey(theme.key), theme);
      }
      expect(FlipClockTheme.fromKey('unknown'), FlipClockTheme.app);
      expect(FlipClockTheme.fromKey(null), FlipClockTheme.app);
    });

    test('every theme resolves cleanly in light and dark brightness', () {
      for (final brightness in Brightness.values) {
        final appPalette = SaatyPalette.of(brightness);
        for (final theme in FlipClockTheme.values) {
          final resolved = theme.resolve(appPalette, brightness);
          if (theme == FlipClockTheme.amoled) {
            expect(resolved.background, const Color(0xFF000000));
            expect(resolved.isPureBlack, isTrue);
          }
          expect(resolved.topFace, isNotNull);
          expect(resolved.bottomFace, isNotNull);
          expect(resolved.ink, isNotNull);
        }
      }
    });
  });

  Widget wrap(
    Widget child, {
    Brightness brightness = Brightness.dark,
    double width = 500,
    bool disableAnimations = false,
  }) {
    return MediaQuery(
      data: MediaQueryData(
        size: Size(width, 800),
        disableAnimations: disableAnimations,
      ),
      child: MaterialApp(
        theme: buildDesktopTheme(brightness: brightness),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SaatyPaletteScope(
            palette: SaatyPalette.of(brightness),
            metrics: SaatyMetrics.forWidth(width),
            child: Scaffold(body: Center(child: child)),
          ),
        ),
      ),
    );
  }

  group('SaatyFlipClock widget', () {
    testWidgets('renders semantic time, animates cleanly, and settles', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          SaatyFlipClock.fromSeconds(
            remainingSec: 25 * 60,
            phaseBadge: 'تركيز',
            progress: 0.5,
          ),
        ),
      );

      expect(find.byKey(const Key('flip_clock_minutes')), findsOneWidget);
      expect(find.byKey(const Key('flip_clock_seconds')), findsOneWidget);
      expect(find.bySemanticsLabel('25:00'), findsOneWidget);
      expect(find.text('تركيز'), findsWidgets);

      await tester.pumpWidget(
        wrap(
          SaatyFlipClock.fromSeconds(
            remainingSec: 24 * 60 + 59,
            phaseBadge: 'تركيز',
            progress: 0.52,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('24:59'), findsOneWidget);
    });

    testWidgets('supports horizontal and vertical directions', (tester) async {
      await tester.pumpWidget(
        wrap(
          SaatyFlipClock.fromSeconds(
            remainingSec: 15 * 60,
            direction: Axis.horizontal,
            progress: 0.4,
          ),
          width: 600,
        ),
      );
      expect(tester.takeException(), isNull);
      final hMin = tester.getRect(find.byKey(const Key('flip_clock_minutes')));
      final hSec = tester.getRect(find.byKey(const Key('flip_clock_seconds')));
      expect((hMin.center.dy - hSec.center.dy).abs(), lessThan(4));

      await tester.pumpWidget(
        wrap(
          SaatyFlipClock.fromSeconds(
            remainingSec: 15 * 60,
            direction: Axis.vertical,
            progress: 0.4,
            maxTileWidth: 260,
            maxTileHeight: 220,
          ),
          width: 390,
        ),
      );
      expect(tester.takeException(), isNull);
      final vMin = tester.getRect(find.byKey(const Key('flip_clock_minutes')));
      final vSec = tester.getRect(find.byKey(const Key('flip_clock_seconds')));
      expect(vSec.top, greaterThanOrEqualTo(vMin.bottom));
    });

    testWidgets('respects disableAnimations when value changes', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          SaatyFlipClock.fromSeconds(remainingSec: 60),
          disableAnimations: true,
        ),
      );
      await tester.pumpWidget(
        wrap(
          SaatyFlipClock.fromSeconds(remainingSec: 59),
          disableAnimations: true,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('00:59'), findsOneWidget);
    });

    testWidgets('renders all 7 themes and overtime cleanly', (tester) async {
      for (final theme in FlipClockTheme.values) {
        await tester.pumpWidget(
          wrap(
            SaatyFlipClock.fromSeconds(
              remainingSec: -271,
              progress: 1.0,
              flipTheme: theme,
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.bySemanticsLabel('+04:31'), findsOneWidget);
        expect(find.text('+ إضافي'), findsWidgets);
      }
    });
  });

  group('HomeCinemaView & HomeFlipClockView full-screen integration', () {
    Future<void> pumpCinema(
      WidgetTester tester, {
      required Size size,
      required bool flipClockMode,
      FlipClockTheme flipClockTheme = FlipClockTheme.classic,
      Brightness brightness = Brightness.dark,
      int remainingSec = 25 * 60,
      ValueChanged<bool>? onSetFlipClockMode,
      ValueChanged<FlipClockTheme>? onSelectFlipClockTheme,
      VoidCallback? onToggleFlipClockAmoled,
      bool isDesktop = false,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(brightness: brightness),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SaatyPaletteScope(
              palette: SaatyPalette.of(brightness),
              metrics: SaatyMetrics.forWidth(size.width),
              child: Scaffold(
                body: HomeCinemaView(
                  remainingSec: remainingSec,
                  phase: PomodoroPhase.focus,
                  running: true,
                  effectiveHardMode: false,
                  hardModeBroken: false,
                  oledAodMode: false,
                  flipClockMode: flipClockMode,
                  flipClockTheme: flipClockTheme,
                  focusDoneInCycle: 1,
                  phaseTotalSec: 50 * 60,
                  taskText: 'مراجعة محاضرة الخوارزميات',
                  selectedGoal: null,
                  selectedMilestone: null,
                  settings: AppSettings(),
                  showClockAndBattery: false,
                  doubleTapToAmoled: false,
                  clockPill: const SizedBox.shrink(),
                  aodView: const SizedBox.shrink(),
                  onSetOledAodMode: (_) {},
                  onSetFlipClockMode: onSetFlipClockMode,
                  onSelectFlipClockTheme: onSelectFlipClockTheme,
                  onToggleFlipClockAmoled: onToggleFlipClockAmoled,
                  onNotifyFloatingTimer: () {},
                  onRequestStopOrPause: () {},
                  onOpenGoalMilestonePicker: () {},
                  canSplitSession: false,
                  segmentMinutes: 0,
                  onSwitchSubtask: () {},
                  onCompleteSubtaskAndSwitch: () {},
                  onReset: () {},
                  onCancelSession: () {},
                  onSaveSession: () {},
                  onMinimizeTimer: null,
                  isDesktop: isDesktop,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('toggle enters and exits full-screen flip clock', (
      tester,
    ) async {
      final calls = <bool>[];
      await pumpCinema(
        tester,
        size: const Size(390, 844),
        flipClockMode: false,
        onSetFlipClockMode: calls.add,
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byKey(const Key('flip_clock_toggle_btn')));
      await tester.pump();
      expect(calls, [true]);

      await pumpCinema(
        tester,
        size: const Size(390, 844),
        flipClockMode: true,
        onSetFlipClockMode: calls.add,
      );
      expect(find.byType(HomeFlipClockView), findsOneWidget);
      await tester.tap(find.byKey(const Key('flip_clock_toggle_btn')));
      await tester.pump();
      expect(calls, [true, false]);
    });

    final viewports = <String, Size>{
      'portrait phone': const Size(390, 844),
      'landscape phone': const Size(844, 390),
      'tablet portrait': const Size(768, 1024),
      'tablet landscape': const Size(1280, 800),
      'desktop': const Size(1920, 1080),
    };

    for (final entry in viewports.entries) {
      testWidgets('fits ${entry.key} with zero overflow', (tester) async {
        await pumpCinema(
          tester,
          size: entry.value,
          flipClockMode: true,
          onSetFlipClockMode: (_) {},
          isDesktop: entry.key == 'desktop',
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.byType(SaatyFlipClock), findsOneWidget);

        final minRect = tester.getRect(
          find.byKey(const Key('flip_clock_minutes')),
        );
        final secRect = tester.getRect(
          find.byKey(const Key('flip_clock_seconds')),
        );
        if (entry.key == 'portrait phone') {
          expect(secRect.top, greaterThanOrEqualTo(minRect.bottom));
        } else {
          expect((minRect.center.dy - secRect.center.dy).abs(), lessThan(4));
        }
      });
    }

    testWidgets(
      'palette button, theme swatches, AMOLED fade, auto-hide, and banner width work',
      (tester) async {
        final pickedThemes = <FlipClockTheme>[];
        var amoledToggles = 0;

        await pumpCinema(
          tester,
          size: const Size(1280, 800),
          flipClockMode: true,
          flipClockTheme: FlipClockTheme.classic,
          onSetFlipClockMode: (_) {},
          onSelectFlipClockTheme: pickedThemes.add,
          onToggleFlipClockAmoled: () => amoledToggles++,
          isDesktop: true,
        );

        // Chrome starts visible and palette is closed.
        AnimatedOpacity topChrome() => tester.widget<AnimatedOpacity>(
          find.byKey(const Key('flip_clock_top_chrome')),
        );
        expect(topChrome().opacity, 1.0);
        expect(find.byKey(const Key('flip_clock_theme_emerald')), findsNothing);

        // Open palette and pick a theme swatch -> palette closes automatically.
        await tester.tap(find.byKey(const Key('flip_clock_palette_btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('flip_clock_theme_emerald')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('flip_clock_theme_emerald')));
        await tester.pump();
        expect(pickedThemes, [FlipClockTheme.emerald]);
        expect(find.byKey(const Key('flip_clock_theme_emerald')), findsNothing);

        // Auto-fade triggers after idle timeout.
        await tester.pump(const Duration(milliseconds: 1400));
        await tester.pumpAndSettle();
        expect(topChrome().opacity, 0.0);

        // Tap anywhere to reveal chrome again.
        await tester.tapAt(const Offset(40, 400));
        await tester.pumpAndSettle();
        expect(topChrome().opacity, 1.0);

        // Pressing AMOLED invokes callback and immediately fades chrome out.
        await tester.tap(find.byKey(const Key('flip_clock_amoled_btn')));
        await tester.pumpAndSettle();
        expect(amoledToggles, 1);
        expect(topChrome().opacity, 0.0);

        // Render with AMOLED active and verify pure black + dimmed clock +
        // constrained cross-device banner on wide desktop.
        tester.view.physicalSize = const Size(1920, 1080);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildDesktopTheme(brightness: Brightness.dark),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: SaatyPaletteScope(
                palette: SaatyPalette.dark,
                metrics: SaatyMetrics.forWidth(1920),
                child: Scaffold(
                  body: HomeFlipClockView(
                    remainingSec: 25 * 60,
                    phase: PomodoroPhase.focus,
                    running: true,
                    effectiveHardMode: false,
                    hardModeBroken: false,
                    focusDoneInCycle: 1,
                    phaseTotalSec: 50 * 60,
                    taskText: 'مهمة',
                    selectedGoal: null,
                    selectedMilestone: null,
                    settings: AppSettings(),
                    showClockAndBattery: true,
                    clockPill: const Text('13:30'),
                    flipTheme: FlipClockTheme.amoled,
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
                    onCancelSession: () {},
                    onSaveSession: () {},
                    onMinimizeTimer: null,
                    onNotifyFloatingTimer: () {},
                    isDesktop: true,
                    autoHideEnabled: false,
                    crossDeviceBanner: const SizedBox(
                      width: double.infinity,
                      child: Text('متابعة على جهاز آخر'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final bgContainer = tester.widget<AnimatedContainer>(
          find
              .ancestor(
                of: find.byType(SaatyFlipClock),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );
        expect(bgContainer.decoration, const BoxDecoration(color: Colors.black));
        // Unreadable ClockPill is no longer rendered.
        expect(find.text('13:30'), findsNothing);
        // Cross-device banner is constrained instead of stretching full width.
        final bannerSize = tester.getSize(
          find
              .ancestor(
                of: find.text('متابعة على جهاز آخر'),
                matching: find.byType(SizedBox),
              )
              .first,
        );
        expect(bannerSize.width, lessThanOrEqualTo(360));
      },
    );
  });

  group('DesktopTimerCard Flip Clock integration', () {
    testWidgets('toggle and fullscreen buttons invoke callbacks', (
      tester,
    ) async {
      var toggles = 0;
      var fullscreenCalls = 0;

      Widget host({
        required bool flipClockMode,
        required String remaining,
        required String clockLabel,
      }) {
        return MaterialApp(
          theme: buildDesktopTheme(brightness: Brightness.dark),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SaatyPaletteScope(
              palette: SaatyPalette.dark,
              metrics: SaatyMetrics.forWidth(1400),
              child: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 660,
                    child: DesktopTimerCard(
                      phaseLabel: 'جلسة تركيز',
                      sessionLabel: 'جلسة 1 من 4',
                      remaining: remaining,
                      clockLabel: clockLabel,
                      taskName: 'مهمة',
                      meta: '25 دقيقة',
                      progress: 0.4,
                      isRunning: true,
                      flipClockMode: flipClockMode,
                      flipClockTheme: FlipClockTheme.cobalt,
                      onToggleFlipClock: () => toggles++,
                      onOpenFlipClockFullScreen: () => fullscreenCalls++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(
        host(flipClockMode: false, remaining: '15:00', clockLabel: 'متبقي'),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byKey(const Key('desktop_flip_clock_toggle_btn')));
      await tester.pump();
      expect(toggles, 1);

      await tester.pumpWidget(
        host(flipClockMode: true, remaining: '+04:31', clockLabel: 'إضافي'),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel('+04:31'), findsOneWidget);
      expect(find.text('إضافي'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('desktop_flip_clock_fullscreen_btn')),
      );
      await tester.pump();
      expect(fullscreenCalls, 1);
    });
  });

  group('HomeOledAodView Flip Clock integration', () {
    testWidgets('renders dimmed AMOLED flip clock with zero overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(brightness: Brightness.dark),
          home: SaatyPaletteScope(
            palette: SaatyPalette.dark,
            metrics: SaatyMetrics.forWidth(430),
            child: HomeOledAodView(
              remainingSec: 12 * 60 + 34,
              phase: PomodoroPhase.focus,
              effectiveHardMode: false,
              flipClockMode: true,
              taskText: 'تركيز هادئ',
              onExit: () {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final flip = tester.widget<SaatyFlipClock>(find.byType(SaatyFlipClock));
      expect(flip.amoledDim, isTrue);
      expect(flip.flipTheme, FlipClockTheme.amoled);
      expect(flip.showProgressBar, isFalse);
      expect(find.bySemanticsLabel('12:34'), findsOneWidget);
    });
  });

  group('TimerSessionController flipClockFullScreen', () {
    TimerSessionController buildController(AppSessionState state) {
      return TimerSessionController(
        clock: () => DateTime(2026, 12, 26, 12, 0),
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.windows(),
          data: InMemoryAppDataStore(),
          settings: InMemorySettingsStore(),
          reminders: RecordingReminderGateway(),
        ),
        state: state,
        hooks: SessionHooks(
          onChanged: () {},
          refreshWidgets: () async {},
          showSnack: (_) {},
          showSnackBar: (_) {},
          scheduleCloudSync: () {},
          syncStreakRiskReminder: () async {},
          navigatorContext: () => null,
          updateSettings: (updated) async => state.settings = updated,
          rescheduleReminders: () async {},
        ),
      );
    }

    test('setCinemaMode(false) and minimizeTimer() clear flipClockFullScreen', () {
      final state = AppSessionState();
      final controller = buildController(state);

      controller.setCinemaMode(true);
      controller.setFlipClockFullScreen(true);
      expect(controller.flipClockFullScreen, isTrue);

      controller.setCinemaMode(false);
      expect(controller.flipClockFullScreen, isFalse);

      state.activeTimerRunning = true;
      controller.setCinemaMode(true);
      controller.setFlipClockFullScreen(true);
      controller.minimizeTimer();
      expect(controller.flipClockFullScreen, isFalse);
    });
  });
}
