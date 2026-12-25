import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/state/pomodoro_timer.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Overtime in the live session (#98), in the style of
/// `timer_session_tick_test.dart`: a controllable clock, a fast tick, and
/// assertions on what the loop actually did.
///
/// The claim under test is that a session that runs past 00:00 is still one
/// session: nothing completes at zero, the count-up is measured from the same
/// end time, and the row it finally writes says how long it really ran.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
    now = DateTime(2026, 12, 24, 22);
    feedback = NoopTimerFeedback();
    alarm = NoopPomodoroAlarm();
  });

  TimerSessionController build({
    Duration tickInterval = const Duration(milliseconds: 10),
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
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
      ),
      state: state,
      hooks: hooks,
      clock: () => now,
      tickInterval: tickInterval,
      feedback: feedback,
      alarm: alarm,
    );
  }

  Future<void> letItTick([int ticks = 3]) async {
    for (var i = 0; i < ticks; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
  }

  /// Drives the session 90 seconds past its planned end (a 50 minute Pomodoro).
  Future<void> runNinetySecondsPastZero(
    TimerSessionController session, {
    required int total,
  }) async {
    now = now.add(Duration(seconds: total + 90));
    await letItTick(5);
  }

  test('overtime is on by default and applies to the focus phase only',
      () async {
    final session = build();
    addTearDown(session.dispose);

    expect(state.settings.overtimeEnabled, isTrue);
    expect(session.overtimeApplies, isTrue);

    // A break keeps today's behaviour: it ends at zero.
    session.timer.advanceTo(PomodoroPhase.shortBreak, 300);
    expect(session.overtimeApplies, isFalse);
  });

  test('ninety seconds past zero is still one session, with no completion',
      () async {
    final session = build();
    addTearDown(session.dispose);
    final completions = <PomodoroCompletion>[];
    session.completions.listen(completions.add);

    session.startFocusSessionNow();
    final total = session.sessionTotalSec;
    await runNinetySecondsPastZero(session, total: total);

    expect(total, 50 * 60, reason: 'the configured Pomodoro length');
    expect(state.pomodoroSessions, isEmpty, reason: 'zero records no row');
    expect(state.pomodorosToday, 0);
    expect(completions, isEmpty, reason: 'nothing completed at zero');
    expect(session.phase, PomodoroPhase.focus, reason: 'no phase advance');
    expect(session.running, isTrue, reason: 'the session keeps running');
    expect(session.remainingSec, -90, reason: 'the overtime is measured');
    expect(
      session.loggedFocusMinutes,
      51,
      reason: 'the ticks credit whole minutes, so 51:30 credits 51; the row '
          'the session finally writes rounds that up to 52',
    );
    expect(
      feedback.successes,
      1,
      reason: 'the cue at zero still happens, once',
    );
  });

  test('the cue at zero does not repeat on every later tick', () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    final total = session.sessionTotalSec;
    now = now.add(Duration(seconds: total + 3));
    await letItTick(3);
    now = now.add(const Duration(seconds: 20));
    await letItTick(3);

    expect(session.remainingSec, lessThan(-20));
    expect(feedback.successes, 1);
  });

  test('ending the session records exactly one row with the real minutes',
      () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    final total = session.sessionTotalSec; // 50 minutes by default
    await runNinetySecondsPastZero(session, total: total);
    await session.endSession();

    final row = state.pomodoroSessions.single;
    expect(row.durationMinutes, 52);
    expect(row.plannedMinutes, 50);
    expect(row.startedAt, DateTime(2026, 12, 24, 22).millisecondsSinceEpoch);
    expect(row.date, '2026-12-24');
    expect(row.isManual, isFalse);
    expect(row.xpEarned, greaterThan(0), reason: 'a real session earns its XP');
    expect(state.pomodorosToday, 1);
    expect(session.phase, PomodoroPhase.shortBreak,
        reason: 'ending the session advances the phase, as zero used to');
    expect(session.running, isFalse);
  });

  test('a second end is a no-op', () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    await runNinetySecondsPastZero(session, total: session.sessionTotalSec);
    await session.endSession();
    await session.endSession();
    await session.endSession();

    expect(state.pomodoroSessions, hasLength(1));
    expect(state.pomodorosToday, 1);
  });

  test('ending a session before its planned end records the minutes spent',
      () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    now = now.add(const Duration(minutes: 30));
    await letItTick();
    await session.endSession();

    final row = state.pomodoroSessions.single;
    expect(row.durationMinutes, 30);
    expect(row.plannedMinutes, 50);
  });

  test('the round counter advances when the session ends, not at zero',
      () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    final before = session.focusDoneInCycle;
    await runNinetySecondsPastZero(session, total: session.sessionTotalSec);

    expect(session.focusDoneInCycle, before,
        reason: 'the cycle must not skip a round during overtime');

    await session.endSession();
    expect(session.focusDoneInCycle, before + 1);
  });

  test('pausing in overtime freezes the count-up and resuming carries it on',
      () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    final total = session.sessionTotalSec;
    await runNinetySecondsPastZero(session, total: total);
    expect(session.remainingSec, -90);

    session.pause();
    expect(session.remainingSec, -90);
    expect(session.running, isFalse);
    expect(session.timer.isPausedMidSession, isTrue,
        reason: 'a session paused in overtime is still a session in progress');

    now = now.add(const Duration(seconds: 30));
    session.start();
    now = now.add(const Duration(seconds: 10));
    await letItTick();

    expect(session.remainingSec, -100);
  });

  test('the alarm at zero is scheduled with the overtime copy', () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();

    expect(alarm.scheduled, 1);
    expect(alarm.lastOvertime, isTrue);
    expect(alarm.lastPlannedMinutes, 50);
  });

  test('a break still ends at zero while overtime is on', () async {
    final session = build();
    addTearDown(session.dispose);

    session.timer.advanceTo(PomodoroPhase.shortBreak, 5 * 60);
    session.start();
    now = now.add(const Duration(seconds: 5 * 60 + 5));
    await letItTick(5);

    expect(session.phase, PomodoroPhase.focus,
        reason: 'the break finished and rolled on');
    expect(session.remainingSec, greaterThan(0));
    expect(state.pomodoroSessions, isEmpty,
        reason: 'breaks are not recorded');
  });

  group('restore', () {
    test('a snapshot with overtime in flight restores and keeps counting up',
        () async {
      final first = build();
      first.startFocusSessionNow();
      final total = first.sessionTotalSec;
      now = now.add(Duration(seconds: total + 10));
      await letItTick(3);
      expect(first.remainingSec, lessThan(0));
      await first.handleAppPaused();
      first.dispose();

      // Reopened 20 seconds later: still the same session, still counting up.
      now = now.add(const Duration(seconds: 20));
      final second = build();
      addTearDown(second.dispose);
      await second.restorePersistedSession();
      await pumpEventQueue();

      expect(second.timer.running, isTrue);
      expect(second.remainingSec, -30);
      expect(state.pomodoroSessions, isEmpty,
          reason: 'a restored overtime session is not a finished session');
    });

    test('a snapshot whose end is two hours past records the overtime rather '
        'than silently completing', () async {
      final first = build();
      final startedAt = now;
      first.startFocusSessionNow();
      final total = first.sessionTotalSec;
      now = now.add(const Duration(seconds: 30));
      await letItTick();
      await first.handleAppPaused();
      first.dispose();

      // Reopened exactly two hours after the planned end.
      now = startedAt.add(Duration(seconds: total, hours: 2));
      final second = build();
      addTearDown(second.dispose);
      await second.restorePersistedSession();
      await pumpEventQueue();

      expect(state.pomodoroSessions, isEmpty,
          reason: 'the session never reached its end by itself; the user owns '
              'that decision once overtime is on');
      expect(second.timer.running, isTrue);
      expect(second.remainingSec, -2 * 60 * 60,
          reason: 'the count-up measures the gap from the end time');

      await second.endSession();
      final row = state.pomodoroSessions.single;
      expect(row.plannedMinutes, 50);
      expect(
        row.durationMinutes,
        50 + 2 * 60,
        reason: 'the planned fifty minutes plus the two hours it ran past '
            'them, rounded up',
      );
    });

    test('with overtime off an end that went by is still closed as '
        'interrupted', () async {
      state.settings = state.settings.copyWith(overtimeEnabled: false);
      final first = build(tickInterval: const Duration(milliseconds: 10));
      first.startFocusSessionNow();
      now = now.add(const Duration(minutes: 7));
      await letItTick();
      await first.handleAppPaused();
      first.dispose();

      now = now.add(const Duration(hours: 1));
      final second = build();
      addTearDown(second.dispose);
      await second.restorePersistedSession();
      await pumpEventQueue();

      final row = state.pomodoroSessions.single;
      expect(row.durationMinutes, 7);
      expect(row.plannedMinutes, 50);
      expect(row.isManual, isTrue, reason: 'an interrupted row is not a Pomodoro');
      expect(second.timer.running, isFalse);
    });
  });

  test('overtime off keeps the old end at zero', () async {
    state.settings = AppSettings(overtimeEnabled: false);
    final session = build();
    addTearDown(session.dispose);
    final completions = <PomodoroCompletion>[];
    session.completions.listen(completions.add);

    session.startFocusSessionNow();
    final total = session.sessionTotalSec;
    now = now.add(Duration(seconds: total + 5));
    await letItTick(5);

    expect(state.pomodoroSessions, hasLength(1));
    final row = state.pomodoroSessions.single;
    expect(row.durationMinutes, 50);
    expect(row.plannedMinutes, 50);
    expect(completions, hasLength(1));
    expect(alarm.lastOvertime, isFalse);
  });
}
