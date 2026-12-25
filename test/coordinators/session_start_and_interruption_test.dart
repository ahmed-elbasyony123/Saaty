import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Two defects around the instant a session began.
///
/// 1. `started_at` used to be reconstructed as `endedAt - duration` when the
///    row was written. Any pause made that late by the paused time, which moves
///    a session across an hour boundary and, near midnight, into the wrong day,
///    and every statistic that reads the hour (quests, achievements, goal pace,
///    the journal check-in slot) inherited the error.
/// 2. A session the app was killed in the middle of was written as a completed
///    session whose start was roughly "now": the app reopened, the restored
///    snapshot's end time was already past, and the tick completed it.
///
/// These run the controller on a controllable clock so the pause, the kill and
/// the reopen all happen at instants the test chooses.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late AppSessionState state;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    state = AppSessionState();
    state.settings = state.settings.copyWith(focusMinutes: 25);
    now = DateTime(2026, 12, 24, 23, 50);
  });

  /// A controller whose clock is [now]. The ticker is a minute apart by
  /// default, so it never fires inside a test that does not want it; the
  /// killed-app test asks for a fast one because it needs the focus minutes
  /// credited the way a running session credits them.
  TimerSessionController build({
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
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
      ),
      state: state,
      hooks: hooks,
      clock: () => now,
      tickInterval: tickInterval,
      feedback: NoopTimerFeedback(),
      alarm: NoopPomodoroAlarm(),
    );
  }

  Future<void> letItTick([int ticks = 3]) async {
    for (var i = 0; i < ticks; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
  }

  test('a paused session is stamped with the instant it started, not the '
      'instant it ended minus its length', () async {
    final session = build();
    addTearDown(session.dispose);

    session.start(); // 23:50, a 25 minute Pomodoro
    now = DateTime(2026, 12, 24, 23, 55);
    session.pause();
    now = DateTime(2026, 12, 25, 0, 15); // twenty minutes paused
    session.start();
    now = DateTime(2026, 12, 25, 0, 35); // the last twenty minutes
    await session.completeCurrentPhase();

    final row = state.pomodoroSessions.single;
    expect(
      DateTime.fromMillisecondsSinceEpoch(row.startedAt),
      DateTime(2026, 12, 24, 23, 50),
      reason: 'the paused time must not be pushed onto the start',
    );
    expect(
      row.date,
      '2026-12-24',
      reason: 'the session belongs to the day it started in',
    );
    expect(row.durationMinutes, 25);
  });

  test('a session the app was killed in is recorded with its real start and '
      'is not a completed Pomodoro', () async {
    // Overtime off, because with it on the session never reached its end by
    // itself: the app reopening finds a session in overtime, not a session
    // that was interrupted (#98).
    state.settings = state.settings.copyWith(overtimeEnabled: false);
    final first = build(tickInterval: const Duration(milliseconds: 10));
    first.start(); // 23:50, a 25 minute Pomodoro
    now = DateTime(2026, 12, 24, 23, 57); // seven minutes in
    await letItTick();
    await first.handleAppPaused(); // the snapshot the app leaves behind
    first.dispose();

    // The app comes back an hour later: the phase's end time is long past.
    now = DateTime(2026, 12, 25, 1, 0);
    final second = build();
    addTearDown(second.dispose);
    await second.restorePersistedSession();
    await pumpEventQueue();

    final row = state.pomodoroSessions.single;
    expect(
      DateTime.fromMillisecondsSinceEpoch(row.startedAt),
      DateTime(2026, 12, 24, 23, 50),
      reason: 'the start is the instant the user pressed start',
    );
    expect(
      row.date,
      '2026-12-24',
      reason: 'the session belongs to the day it started in',
    );
    expect(
      row.durationMinutes,
      7,
      reason: 'the minutes actually credited before the app went away',
    );
    expect(
      row.isManual,
      isTrue,
      reason: 'it never finished, so it must not count as a live Pomodoro',
    );
    expect(row.xpEarned, 0, reason: 'a session that never finished earns no XP');
    expect(state.pomodorosToday, 0);
    expect(
      state.focusMinutesToday,
      7,
      reason: 'the running session already credited those minutes once',
    );
    expect(second.timer.running, isFalse, reason: 'nothing is left running');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('saaty_active_pomo_v1'), isNull,
        reason: 'the stale snapshot is consumed, not resumed');
  });

  test('a session still running when the app reopens keeps its real start',
      () async {
    final first = build(tickInterval: const Duration(milliseconds: 10));
    first.start(); // 23:50
    now = DateTime(2026, 12, 24, 23, 55);
    await letItTick();
    await first.handleAppPaused();
    first.dispose();

    // Reopened five minutes later: the end time is still ahead, so the session
    // resumes instead of being closed.
    now = DateTime(2026, 12, 25, 0, 0);
    final second = build();
    addTearDown(second.dispose);
    await second.restorePersistedSession();
    expect(second.timer.running, isTrue);

    now = DateTime(2026, 12, 25, 0, 15);
    await second.completeCurrentPhase();

    final row = state.pomodoroSessions.single;
    expect(
      DateTime.fromMillisecondsSinceEpoch(row.startedAt),
      DateTime(2026, 12, 24, 23, 50),
    );
    expect(row.durationMinutes, 25);
    expect(row.isManual, isFalse);
  });

  test('an uninterrupted session still records exactly what it recorded '
      'before', () async {
    final session = build();
    addTearDown(session.dispose);

    now = DateTime(2026, 12, 24, 21, 0);
    session.start();
    now = DateTime(2026, 12, 24, 21, 25); // the full 25 minutes
    await session.completeCurrentPhase();

    final row = state.pomodoroSessions.single;
    expect(
      DateTime.fromMillisecondsSinceEpoch(row.startedAt),
      DateTime(2026, 12, 24, 21, 0),
    );
    expect(row.date, '2026-12-24');
    expect(row.durationMinutes, 25);
    expect(row.isManual, isFalse);
    expect(row.xpEarned, greaterThan(0));
    expect(state.pomodorosToday, 1);
    expect(state.settings.totalPomodoros, 1);
  });
}
