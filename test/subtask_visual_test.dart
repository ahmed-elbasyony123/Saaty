import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform_capabilities.dart';
import 'package:saaty_journal/screens/goals_screen.dart';
import 'package:saaty_journal/screens/home/home_cinema_view.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';

Goal _goal() => Goal(
  id: 'g1',
  title: 'مشروع التخرج',
  category: 'دراسة',
  targetHours: 20,
  loggedMinutes: 300,
  lastWorkedDate: '2026-12-23',
  milestones: [
    GoalMilestone(id: 'm1', goalId: 'g1', text: 'كتابة المقدمة', spentMinutes: 60),
    GoalMilestone(id: 'm2', goalId: 'g1', text: 'مراجعة المصادر', spentMinutes: 30),
    GoalMilestone(id: 'm3', goalId: 'g1', text: 'تحليل النتائج'),
  ],
);

Widget _cinema({required bool canSplit, int segmentMinutes = 10}) {
  return MaterialApp(
    home: Scaffold(
      body: HomeCinemaView(
      remainingSec: 900,
      phase: PomodoroPhase.focus,
      running: true,
      effectiveHardMode: false,
      hardModeBroken: false,
      oledAodMode: false,
      focusDoneInCycle: 0,
      phaseTotalSec: 1500,
      taskText: 'مشروع التخرج',
      selectedGoal: _goal(),
      selectedMilestone: _goal().milestones.first,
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
      canSplitSession: canSplit,
      segmentMinutes: segmentMinutes,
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
  testWidgets('focus view offers the done button while a split is possible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_cinema(canSplit: true));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('خلصتها'), findsOneWidget);
    // `TextButton.icon` builds a private subclass on older Flutter versions
    // (3.35, the declared floor) and a plain TextButton on newer ones.
    // `find.byType` matches the exact runtime type, so the predicate keeps this
    // test about the button's state rather than about which SDK built it.
    final button = tester.widget<TextButton>(
      find.ancestor(
        of: find.text('خلصتها'),
        matching: find.byWidgetPredicate((w) => w is TextButton),
      ),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('focus view hides the done button when a split is not possible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_cinema(canSplit: false));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('خلصتها'), findsNothing);
  });

}
