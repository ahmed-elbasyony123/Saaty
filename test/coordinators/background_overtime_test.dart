import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tiny widget that mirrors `HomeScreen.didChangeAppLifecycleState` so the
/// lifecycle test drives pause -> 10h gap -> resume through Flutter's real
/// observer pipeline.
class _LifecycleHost extends StatefulWidget {
  const _LifecycleHost({required this.controller});
  final TimerSessionController controller;

  @override
  State<_LifecycleHost> createState() => _LifecycleHostState();
}

class _LifecycleHostState extends State<_LifecycleHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      widget.controller.handleAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      widget.controller.handleAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const hardModeChannel = MethodChannel('com.saaty.app/hard_mode');

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late AppSessionState state;
  late DateTime now;
  late NoopTimerFeedback feedback;
  late NoopPomodoroAlarm alarm;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    state = AppSessionState();
    state.settings = state.settings.copyWith(
      focusMinutes: 50,
      overtimeEnabled: true,
      foregroundTimerServiceEnabled: true,
    );
    now = DateTime(2026, 12, 25, 9, 0);
    feedback = NoopTimerFeedback();
    alarm = NoopPomodoroAlarm();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hardModeChannel, (call) async => true);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hardModeChannel, null);
  });

  TimerSessionController build({
    PlatformCapabilities capabilities = const PlatformCapabilities.android(),
    Duration tickInterval = const Duration(minutes: 1),
  }) {
    final hooks = SessionHooks(
      onChanged: () {},
      refreshWidgets: () async {},
      showSnack: (_) {},
      showSnackBar: (_) {},
      scheduleCloudSync: () {},
      syncStreakRiskReminder: () async {},
      navigatorContext: () => null,
      updateSettings: (updated) async {
        state.settings = updated;
        await settingsStore.saveSettings(updated);
      },
      rescheduleReminders: () async {},
    );
    return TimerSessionController(
      dependencies: AppDependencies.fake(
        capabilities: capabilities,
        data: data,
        settings: settingsStore,
        reminders: RecordingReminderGateway(),
      ),
      state: state,
      hooks: hooks,
      clock: () => now,
      tickInterval: tickInterval,
      feedback: feedback,
      alarm: alarm,
    );
  }

  group('backgrounded session completion (#154)', () {
    test('backgrounding with 5 min left and returning 10 hours later records '
        '1 completed session at planned length with 0 overtime', () async {
      final session = build();
      addTearDown(session.dispose);
      final completions = <PomodoroCompletion>[];
      session.completions.listen(completions.add);

      final startedAt = now;
      session.start();
      now = startedAt.add(const Duration(minutes: 45)); // 5 min left
      await session.handleAppPaused();

      now = now.add(const Duration(hours: 10));
      await session.handleAppResumed();
      await pumpEventQueue();

      expect(session.running, isFalse);
      expect(session.phase, PomodoroPhase.shortBreak);
      expect(completions, hasLength(1));
      expect(completions.single.durationMinutes, 50);

      final rows = await data.getAllPomodoroSessions();
      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.endedReason, PomodoroSession.reasonCompleted);
      expect(row.isManual, isFalse);
      expect(row.durationMinutes, 50);
      expect(row.plannedMinutes, 50);
      expect(row.startedAt, startedAt.millisecondsSinceEpoch);
      expect(row.xpEarned, greaterThan(0));
      expect(row.awaySec, 300, reason: 'away time is capped at planned end');
      expect(state.pomodorosToday, 1);
      expect(state.focusMinutesToday, 50);
      expect(state.settings.totalPomodoros, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('saaty_active_pomo_v1'), isNull);
    });

    test('foreground overtime freezes while backgrounded and resumes cleanly '
        'without absorbing a 10-hour gap', () async {
      final session = build(tickInterval: const Duration(milliseconds: 10));
      addTearDown(session.dispose);

      final startedAt = now;
      session.start();
      // Enter foreground overtime by 90 seconds (51:30 elapsed).
      now = startedAt.add(const Duration(minutes: 50, seconds: 90));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(session.remainingSec, -90);

      // Background for 10 hours.
      await session.handleAppPaused();
      now = now.add(const Duration(hours: 10));
      await session.handleAppResumed();

      expect(session.running, isTrue);
      expect(session.remainingSec, -90,
          reason: 'overtime must freeze at background instant');
      expect(state.pomodoroSessions, isEmpty);

      // Ten more seconds in the foreground resume count-up smoothly.
      now = now.add(const Duration(seconds: 10));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(session.remainingSec, -100);

      await session.endSession();
      final row = (await data.getAllPomodoroSessions()).single;
      expect(row.plannedMinutes, 50);
      expect(row.durationMinutes, 52,
          reason: '50m planned + 1m40s foreground overtime, rounded up');
      expect(row.endedReason, PomodoroSession.reasonCompleted);
    });

    test('a break reaching zero while backgrounded advances without recording '
        'a focus session', () async {
      final session = build();
      addTearDown(session.dispose);

      session.timer.advanceTo(PomodoroPhase.shortBreak, 5 * 60);
      session.start();
      now = now.add(const Duration(minutes: 2));
      await session.handleAppPaused();
      now = now.add(const Duration(hours: 10));
      await session.handleAppResumed();
      await pumpEventQueue();

      expect(session.running, isFalse);
      expect(session.phase, PomodoroPhase.focus);
      expect(await data.getAllPomodoroSessions(), isEmpty);
    });

    test('foreground overtime still counts up when the app stays open',
        () async {
      final session = build(tickInterval: const Duration(milliseconds: 10));
      addTearDown(session.dispose);

      session.start();
      now = now.add(const Duration(minutes: 50, seconds: 75));
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(session.running, isTrue);
      expect(session.phase, PomodoroPhase.focus);
      expect(session.remainingSec, -75);
      expect(await data.getAllPomodoroSessions(), isEmpty);
    });
  });

  group('killed and restored session (#154)', () {
    test('restoring 10 hours later records 1 completed session at planned '
        'length preserving startedAt, sessionId, segments, and capped '
        'telemetry', () async {
      final goal = Goal(
        id: 'g1',
        title: 'Arabic',
        category: 'study',
        targetHours: 10,
        milestones: [
          GoalMilestone(id: 'm1', goalId: 'g1', text: 'Grammar'),
        ],
      );
      state.goals = [goal];
      await data.upsertGoal(goal);
      state.currentGoalId = 'g1';
      state.currentMilestoneId = 'm1';

      final first = build(tickInterval: const Duration(milliseconds: 10));
      final startedAt = now;
      first.start();
      final originalSessionId = first.activeSessionId!;

      // Switch subtask after 20 minutes.
      now = startedAt.add(const Duration(minutes: 20));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      first.closeActiveSegment();
      state.currentMilestoneId = null;

      // Background with 5 minutes remaining, then kill the app.
      now = startedAt.add(const Duration(minutes: 45));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      await first.handleAppPaused();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      first.dispose();

      // Restore 10 hours later on a fresh controller.
      now = startedAt.add(const Duration(hours: 10, minutes: 45));
      final revived = build();
      addTearDown(revived.dispose);
      await revived.restorePersistedSession();

      expect(revived.running, isFalse);
      expect(revived.phase, PomodoroPhase.shortBreak);
      final rows = await data.getAllPomodoroSessions();
      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.id, originalSessionId);
      expect(row.endedReason, PomodoroSession.reasonCompleted);
      expect(row.isManual, isFalse);
      expect(row.durationMinutes, 50);
      expect(row.plannedMinutes, 50);
      expect(row.startedAt, startedAt.millisecondsSinceEpoch);
      expect(row.xpEarned, greaterThan(0));
      expect(row.awaySec, 300, reason: 'away stretch is capped at savedEndMs');
      expect(row.segments, hasLength(2));
      expect(row.segments[0].minutes, 20);
      expect(row.segments[0].milestoneId, 'm1');
      expect(row.segments[1].minutes, 30);
      expect(state.pomodorosToday, 1);
      expect(state.focusMinutesToday, 50);
      expect(state.settings.totalPomodoros, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('saaty_active_pomo_v1'), isNull);
    });

    test('restoring days later (e.g. reinstall backup restore) completes on '
        'the original day without touching today stats', () async {
      final first = build();
      final startedAt = now;
      first.start();
      now = startedAt.add(const Duration(minutes: 10));
      await first.handleAppPaused();
      first.dispose();

      // Simulate restore 5 days later.
      now = startedAt.add(const Duration(days: 5));
      final revived = build();
      addTearDown(revived.dispose);
      await revived.restorePersistedSession();

      expect(revived.running, isFalse);
      final row = (await data.getAllPomodoroSessions()).single;
      expect(row.endedReason, PomodoroSession.reasonCompleted);
      expect(row.durationMinutes, 50);
      expect(row.plannedMinutes, 50);
      expect(row.date, '2026-12-25');
      expect(state.pomodorosToday, 0);
      expect(state.focusMinutesToday, 0);
      expect(state.settings.totalPomodoros, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('saaty_active_pomo_v1'), isNull);
    });
  });

  testWidgets('lifecycle pause -> 10h gap -> resume records 1 completed session '
      'with 0 overtime', (tester) async {
    final session = build();
    addTearDown(session.dispose);

    await tester.pumpWidget(_LifecycleHost(controller: session));
    session.start();
    now = now.add(const Duration(minutes: 45));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    now = now.add(const Duration(hours: 10));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(session.running, isFalse);
    final rows = await data.getAllPomodoroSessions();
    expect(rows, hasLength(1));
    expect(rows.single.endedReason, PomodoroSession.reasonCompleted);
    expect(rows.single.durationMinutes, 50);
    expect(rows.single.plannedMinutes, 50);
    expect(state.pomodorosToday, 1);
  });

  test('Android foreground service and notification contracts stop chronometer '
      'at zero when overtime is disabled (#154)', () {
    final kt = File('android_config/SaatyTimerForegroundService.kt.tmpl')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    expect(
      kt,
      contains('if (remSec <= 0 && !overtimeEnabled)'),
      reason: 'tick loop must stop cleanly at zero when overtime is off',
    );
    expect(
      kt,
      contains(
        'if (remSec > 0 || overtimeEnabled) {\n'
        '                    handler.postDelayed(tickRunnable, 1000L)\n'
        '                } else {\n'
        '                    stopServiceClean()\n'
        '                }',
      ),
      reason: 'ACTION_START must stop cleanly when already at/past zero '
          'without overtime',
    );
    expect(
      kt,
      contains(
        'if (!isPaused && endTimeMs > 0L && (remainingSec > 0 || overtimeEnabled))',
      ),
      reason: 'buildNotification must disable usesChronometer at zero when '
          'overtime is off',
    );

    final notif = File('lib/services/notification_service.dart')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    expect(notif, contains('chronometerCountDown: true'));
    expect(notif, contains('timeoutAfter: remainingMs'));
    expect(notif, contains('if (remainingMs <= 0) return;'));
  });
}
