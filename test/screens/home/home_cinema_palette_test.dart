import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/home/home_cinema_view.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';

/// The session surface has one palette per brightness, taken from the shell,
/// not a navy gradient of its own.
///
/// The old screen hard-coded `0xFF0B1120` and `Colors.white`, so on the light
/// theme the chrome was paper and the session screen alone was navy. A test
/// that only checks the constants exist would pass while that was still true,
/// so these read the widgets that actually paint: the surface's gradient, the
/// clock's ink and the ring's colour.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpCinema(
    WidgetTester tester,
    Brightness brightness, {
    Size size = const Size(1280, 800),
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
                remainingSec: 25 * 60,
                phase: PomodoroPhase.focus,
                running: true,
                effectiveHardMode: false,
                hardModeBroken: false,
                oledAodMode: false,
                focusDoneInCycle: 0,
                phaseTotalSec: 50 * 60,
                taskText: 'مشروع التخرج',
                selectedGoal: null,
                selectedMilestone: null,
                settings: AppSettings(),
                showClockAndBattery: false,
                doubleTapToAmoled: false,
                clockPill: const SizedBox.shrink(),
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
  }

  /// The surface is the only Container above the ring.
  Container surface(WidgetTester tester) => tester.widget<Container>(
    find
        .ancestor(
          of: find.byType(CircularProgressIndicator),
          matching: find.byType(Container),
        )
        .first,
  );

  for (final brightness in Brightness.values) {
    testWidgets('the session surface paints the $brightness palette', (
      tester,
    ) async {
      await pumpCinema(tester, brightness);
      final palette = SaatyPalette.of(brightness);

      final decoration = surface(tester).decoration as BoxDecoration;
      expect(
        decoration.color,
        palette.canvas,
        reason: 'the session canvas is the shell canvas, exactly',
      );
      expect(
        decoration.gradient,
        isNull,
        reason: 'no gradient toward the card colour: one colour per version',
      );

      final clock = tester.widget<Text>(find.text('25:00'));
      expect(
        clock.style?.color,
        palette.inkPrimary,
        reason: 'the clock is the palette ink, so it stays readable on paper',
      );

      final ring = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(ring.valueColor?.value, palette.accent);
    });
  }

  testWidgets('the light session surface is paper, not the old navy', (
    tester,
  ) async {
    await pumpCinema(tester, Brightness.light);
    final decoration = surface(tester).decoration as BoxDecoration;

    // The exact colour the screen used to paint regardless of theme.
    expect(decoration.color, isNot(const Color(0xFF0B1120)));
    expect(decoration.color, SaatyPalette.light.canvas);
    expect(
      SaatyPalette.light.canvas.computeLuminance(),
      greaterThan(0.5),
      reason: 'paper, not navy',
    );
  });

  testWidgets('the controls row follows the palette too', (tester) async {
    await pumpCinema(tester, Brightness.light);
    // `FilledButton.icon` is a subclass of FilledButton on the 3.35 floor and
    // a plain FilledButton on stable, so match the family rather than the exact
    // runtime type: byType() compares runtime types and misses the subclass.
    final buttons = find.byWidgetPredicate((w) => w is FilledButton);
    expect(
      buttons,
      findsOneWidget,
      reason: 'the session footer has exactly one filled control',
    );
    final play = tester.widget<FilledButton>(buttons);
    final style = play.style!;
    expect(style.backgroundColor?.resolve({}), SaatyPalette.light.accent);
    // The label on the filled control is the accent's own on-ink, not the
    // canvas: it is measured at 4.5:1 against the accent it sits on.
    expect(style.foregroundColor?.resolve({}), SaatyPalette.light.accentOn);
  });

  // The banner used to be wrapped in ThemeData.dark, which is the same bug in
  // a smaller place: a light session with a dark banner on it.
  testWidgets('a remote banner keeps the session palette', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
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
                remainingSec: 25 * 60,
                phase: PomodoroPhase.focus,
                running: true,
                effectiveHardMode: false,
                hardModeBroken: false,
                oledAodMode: false,
                focusDoneInCycle: 0,
                phaseTotalSec: 50 * 60,
                taskText: 'مشروع التخرج',
                selectedGoal: null,
                selectedMilestone: null,
                settings: AppSettings(),
                showClockAndBattery: false,
                doubleTapToAmoled: false,
                clockPill: const SizedBox.shrink(),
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
                isRemoteControlled: true,
                crossDeviceBanner: const Text('جلسة على جهاز آخر'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final banner = tester.widget<Text>(find.text('جلسة على جهاز آخر'));
    final theme = Theme.of(
      tester.element(find.text('جلسة على جهاز آخر')),
    );
    expect(theme.brightness, Brightness.light,
        reason: 'the banner is not forced dark on a light session');
    expect(banner, isNotNull);
    // And the controls are gone while another device owns the session.
    expect(find.text('إيقاف مؤقت'), findsNothing);
  });
}
