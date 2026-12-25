import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform_capabilities.dart';
import 'package:saaty_journal/screens/home/home_cinema_view.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';

/// The focus screen past zero (#98): the ring shows the count-up, and the
/// countdown's `00:00` is never what a running session reads.
Widget _cinema(int remainingSec) {
  return MaterialApp(
    home: Scaffold(
      body: HomeCinemaView(
        remainingSec: remainingSec,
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
        doubleTapToAmoled: true,
        caps: const PlatformCapabilities.windows(),
        clockPill: const SizedBox.shrink(),
        aodView: const SizedBox.shrink(),
        onToggleClockAndBattery: () {},
        onSetOledAodMode: (_) {},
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
      ),
    ),
  );
}

void main() {
  /// A phone-sized surface: the cinema view is a full-screen Column and the
  /// default 800x600 test window overflows it.
  Future<void> pump(WidgetTester tester, int remainingSec) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_cinema(remainingSec));
  }

  testWidgets('an overtime session shows +MM:SS', (tester) async {
    await pump(tester, -4 * 60 - 31);

    expect(find.text('+04:31'), findsOneWidget);
    expect(find.text('00:00'), findsNothing);
  });

  testWidgets('a counting session shows the countdown', (tester) async {
    await pump(tester, 12 * 60 + 34);

    expect(find.text('12:34'), findsOneWidget);
    expect(find.text('+12:34'), findsNothing);
  });
}
