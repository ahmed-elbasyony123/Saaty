import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The end of a focus session (#166), in the style of
/// `timer_session_tick_test.dart`: a controllable clock, a fast tick, and
/// assertions on what the loop actually did.
///
/// With overtime on the session no longer counts up past 00:00. The clock stops
/// at zero and the completion screen asks what to do: extra time in whole
/// minutes, the break, or skipping it. The row is written once, when the user
/// leaves that screen, and it carries the extension minutes actually worked.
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

  /// Runs the session to its planned end and lets the tick reach zero.
  Future<void> runToZero(
    TimerSessionController session, {
    required int total,
  }) async {
    now = now.add(Duration(seconds: total));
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

  test('reaching zero stops the clock and asks for a decision', () async {
    final session = build();
    addTearDown(session.dispose);
    final completions = <PomodoroCompletion>[];
    session.completions.listen(completions.add);

    session.startFocusSessionNow();
    final total = session.sessionTotalSec;
    await runToZero(session, total: total);

    expect(total, 50 * 60, reason: 'the configured Pomodoro length');
    expect(state.pomodoroSessions, isEmpty, reason: 'nothing is recorded yet');
    expect(state.pomodorosToday, 0);
    expect(completions, isEmpty, reason: 'the decision is the surface here');
    expect(session.phase, PomodoroPhase.focus, reason: 'no phase advance');
    expect(session.running, isFalse, reason: 'the clock stops at zero');
    expect(session.remainingSec, 0);
    expect(session.awaitingDecision, isTrue);
    expect(feedback.successes, 1, reason: 'the cue at zero happens once');
  });

  test('nothing counts up while the decision is pending', () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    await runToZero(session, total: session.sessionTotalSec);

    // Ten minutes of wall clock with the screen still open.
    now = now.add(const Duration(minutes: 10));
    await letItTick(5);

    expect(session.remainingSec, 0, reason: 'no unattended count-up');
    expect(session.awaitingDecision, isTrue);
    expect(state.pomodoroSessions, isEmpty);
    expect(session.loggedFocusMinutes, 50, reason: 'the planned length only');
  });

  test('extra time resumes the same session and is recorded with it',
      () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    await runToZero(session, total: session.sessionTotalSec);
    await session.extendFocus(5);

    expect(session.awaitingDecision, isFalse);
    expect(session.running, isTrue);
    expect(session.remainingSec, 5 * 60, reason: 'the granted block counts down');
    expect(session.sessionTotalSec, 55 * 60);

    // The extension runs out: the screen comes back, still unrecorded.
    now = now.add(const Duration(minutes: 5));
    await letItTick(5);
    expect(session.awaitingDecision, isTrue);
    expect(state.pomodoroSessions, isEmpty);

    await session.completeAwaiting(skipBreak: false);

    final row = state.pomodoroSessions.single;
    expect(row.durationMinutes, 55, reason: 'planned 50 plus the 5 granted');
    expect(row.plannedMinutes, 50, reason: 'the plan is still the plan');
    expect(row.isManual, isFalse);
    expect(row.xpEarned, greaterThan(0));
    expect(row.breakSkipped, isNull, reason: 'no skip decision was made');
    expect(state.pomodorosToday, 1);
  });

  test('a chip is permission for time, not a grant of minutes', () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    await runToZero(session, total: session.sessionTotalSec);
    await session.extendFocus(10);
    // Four of the ten granted minutes are worked, then the user leaves.
    now = now.add(const Duration(minutes: 4));
    await letItTick(3);
    // Leaving mid-extension is the end control's job, not the pending state's.
    await session.endSession();

    final row = state.pomodoroSessions.single;
    expect(row.durationMinutes, 54, reason: 'the four minutes actually spent');
  });

  test('completing records the session and arms the break without starting it',
      () async {
    final session = build();
    addTearDown(session.dispose);
    final completions = <PomodoroCompletion>[];
    session.completions.listen(completions.add);

    session.startFocusSessionNow();
    await runToZero(session, total: session.sessionTotalSec);
    await session.completeAwaiting(skipBreak: false);

    expect(state.pomodoroSessions.single.durationMinutes, 50);
    expect(session.phase, PomodoroPhase.shortBreak);
    expect(session.running, isFalse, reason: 'the break waits for its tap');
    expect(session.awaitingDecision, isFalse);
    expect(
      completions,
      isEmpty,
      reason: 'the completion screen is the surface, not the cutscene',
    );
  });

  test('skipping the break arms the next focus round and marks the row',
      () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    await runToZero(session, total: session.sessionTotalSec);
    await session.completeAwaiting(skipBreak: true);

    final row = state.pomodoroSessions.single;
    expect(row.breakSkipped, isTrue);
    expect(session.phase, PomodoroPhase.focus);
    expect(session.focusDoneInCycle, 1);
    expect(session.running, isFalse);
  });

  test('ending while the decision is pending records the session', () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    await runToZero(session, total: session.sessionTotalSec);
    await session.endSession();

    final row = state.pomodoroSessions.single;
    expect(row.durationMinutes, 50);
    expect(session.phase, PomodoroPhase.shortBreak);
    expect(session.awaitingDecision, isFalse);
  });

  test('discarding while the decision is pending records nothing', () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    await runToZero(session, total: session.sessionTotalSec);
    session.resetCurrentPhase();

    expect(state.pomodoroSessions, isEmpty);
    expect(session.awaitingDecision, isFalse);
    expect(session.phase, PomodoroPhase.focus);
  });

  test('the last round of a set is followed by the long break', () async {
    final session = build();
    addTearDown(session.dispose);
    state.settings = state.settings.copyWith(pomodoroRounds: 4);

    for (var round = 1; round <= 4; round++) {
      session.startFocusSessionNow();
      await runToZero(session, total: session.sessionTotalSec);
      final last = round == 4;
      await session.completeAwaiting(skipBreak: false);
      expect(
        session.phase,
        last ? PomodoroPhase.longBreak : PomodoroPhase.shortBreak,
        reason: 'round $round',
      );
      if (!last) session.skipBreak();
    }
  });
}
