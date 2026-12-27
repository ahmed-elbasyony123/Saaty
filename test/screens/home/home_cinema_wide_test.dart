import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/home/home_cinema_view.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/saaty_lottie.dart';

/// The session screen on a desktop window.
///
/// It used to be the phone column at every width: a 440 px cap with a 240 px
/// ring centred in a dead field. Above [HomeCinemaView.wideBreakpoint] the
/// timer now owns the window, so these tests read the painted sizes rather
/// than the code's intentions.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpCinema(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDesktopTheme(brightness: Brightness.light),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SaatyPaletteScope(
            palette: SaatyPalette.light,
            metrics: SaatyMetrics.forWidth(size.width),
            child: Scaffold(
              body: HomeCinemaView(
                remainingSec: 49 * 60 + 42,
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

  double ringWidth(WidgetTester tester) =>
      tester.getSize(find.byType(CircularProgressIndicator)).width;

  testWidgets('at 1280 the ring grows past the phone column', (tester) async {
    await pumpCinema(tester, const Size(1280, 800));

    expect(tester.takeException(), isNull);
    expect(
      ringWidth(tester),
      greaterThan(300),
      reason: 'a 240 px ring in a 1280 px window is the dead field he saw',
    );
  });

  testWidgets('at 1280 the mascot sits beside the timer, not above it', (
    tester,
  ) async {
    await pumpCinema(tester, const Size(1280, 800));

    final mascot = tester.getRect(find.byType(SaatyLottie));
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    expect(
      (mascot.center.dx - ring.center.dx).abs(),
      greaterThan(100),
      reason: 'the wide composition is a row: mascot next to the ring',
    );
    expect(
      (mascot.center.dy - ring.center.dy).abs(),
      lessThan(ring.height),
      reason: 'the two sit on one line',
    );
  });

  testWidgets('the goal line and the round dots stay above the clock', (
    tester,
  ) async {
    await pumpCinema(tester, const Size(1280, 800));

    final task = tester.getRect(find.text('العمل على أهم مهمة اليوم'));
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    expect(
      task.bottom,
      lessThanOrEqualTo(ring.top),
      reason: 'the supporting line belongs above the timer, not beside it',
    );
  });

  testWidgets('a phone keeps the established single column', (tester) async {
    await pumpCinema(tester, const Size(420, 900));

    expect(tester.takeException(), isNull);
    expect(ringWidth(tester), 240);
    final mascot = tester.getRect(find.byType(SaatyLottie));
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    expect(
      mascot.bottom,
      lessThanOrEqualTo(ring.top),
      reason: 'on a phone the mascot still stacks above the ring',
    );
  });

  testWidgets('a 1024 tablet reaches the wide composition at 736 px of '
      'content', (tester) async {
    // 1024 - 12 - 12 (shell insets) - 240 (sidebar) - 24 (gutter) = 736.
    await pumpCinema(tester, const Size(736, 1260));

    expect(tester.takeException(), isNull);
    final mascot = tester.getRect(find.byType(SaatyLottie));
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    expect(
      (mascot.center.dx - ring.center.dx).abs(),
      greaterThan(100),
      reason: 'the tablet gets the same row as the desktop',
    );
    // Height-driven: 1260 - 420 = 840, capped at the 420 maximum.
    expect(ringWidth(tester), 420);
  });

  testWidgets('an 834 tablet stays in the phone column at 546 px of content', (
    tester,
  ) async {
    // 834 - 12 - 12 - 240 - 24 = 546, below the 720 threshold.
    await pumpCinema(tester, const Size(546, 900));

    expect(tester.takeException(), isNull);
    expect(ringWidth(tester), 240);
    final mascot = tester.getRect(find.byType(SaatyLottie));
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    expect(mascot.bottom, lessThanOrEqualTo(ring.top));
  });

  testWidgets('the narrowest wide content area does not overflow', (
    tester,
  ) async {
    // 720 px of content leaves 640 px inside the body's 40 px padding, against
    // the 626 px the mascot, the gap and the largest ring need.
    await pumpCinema(tester, const Size(720, 1000));

    expect(tester.takeException(), isNull);
    expect(ringWidth(tester), 420);
  });

  testWidgets('the subtask chip has a 48 dp tap target without growing', (
    tester,
  ) async {
    await pumpCinema(tester, const Size(420, 900));

    final chip = find.text('ربط بهدف وخطوة فرعية');
    expect(chip, findsOneWidget);
    final tapTarget = tester.getSize(
      find.ancestor(of: chip, matching: find.byType(InkWell)).first,
    );
    expect(
      tapTarget.height,
      greaterThanOrEqualTo(48),
      reason: 'a 34 px pill is a poor finger target',
    );
    // The pill itself is unchanged: the extra height is padding around it.
    final pill = tester.getSize(
      find.ancestor(of: chip, matching: find.byType(Row)).first,
    );
    expect(pill.height, lessThan(24), reason: 'the chip must look the same');
  });
}
