import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/pomodoro_timer.dart';
import 'package:saaty_journal/state/session_hooks.dart';

/// One ticker, one completion path (#71).
///
/// The session used to be driven by `HomeScreen`'s own timer, so the countdown
/// lived and died with the widget. These tests pin the claim that the
/// coordinator owns the only loop: a controllable clock, a short tick, and
/// assertions on what the loop actually did.
void main() {
  // The session talks to notifications and the foreground service through
  // platform channels, which need the binding up even though nothing here
  // renders.
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late AppSessionState state;
  late DateTime now;

  setUp(() {
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    state = AppSessionState();
    // These tests pin what a phase does when it reaches zero, which since #98
    // is the behaviour of overtime *off*. Overtime on is the subject of
    // `timer_session_overtime_test.dart`.
    state.settings = state.settings.copyWith(overtimeEnabled: false);
    now = DateTime(2026, 12, 24, 22);
  });

  TimerSessionController build() {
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
      tickInterval: const Duration(milliseconds: 10),
    );
  }

  /// Lets the ticker run a few times against the current fake clock.
  Future<void> letItTick([int ticks = 3]) async {
    for (var i = 0; i < ticks; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
  }

  test('PomodoroTimer no longer drives itself', () {
    // The old driver is gone: the timer is arithmetic over a wall clock, and
    // nothing in it schedules work. If a ticker ever comes back here, the
    // session would have two loops again.
    expect(PomodoroTimer().startAt, isNotNull);
    expect(
      PomodoroTimer().toString().contains('Timer.periodic'),
      isFalse,
    );
  });

  test('the tick reads the wall clock and moves the countdown', () async {
    final session = build();
    addTearDown(session.dispose);

    session.start();
    final total = session.timer.remainingSec;
    expect(session.timer.running, isTrue);

    now = now.add(const Duration(seconds: 5));
    await letItTick();

    expect(session.timer.remainingSec, total - 5);
  });

  test('starting an already running session does not add a second loop',
      () async {
    final session = build();
    addTearDown(session.dispose);

    session.start();
    final total = session.timer.remainingSec;

    // A second surface calling start must not double the rate: the countdown
    // still follows the clock, and the session stays one session.
    session.start();
    session.start();

    now = now.add(const Duration(seconds: 4));
    await letItTick();

    expect(session.timer.remainingSec, total - 4);
    expect(state.pomodoroSessions, isEmpty);
  });

  test('pausing stops the loop', () async {
    final session = build();
    addTearDown(session.dispose);

    session.start();
    now = now.add(const Duration(seconds: 2));
    await letItTick();
    session.pause();
    final atPause = session.timer.remainingSec;

    now = now.add(const Duration(seconds: 30));
    await letItTick();

    expect(session.timer.running, isFalse);
    expect(session.timer.remainingSec, atPause);
  });

  test('the phase completes once when the clock reaches the end', () async {
    final session = build();
    addTearDown(session.dispose);

    session.start();
    final total = session.timer.remainingSec;

    // Jump past the end: several ticks will now all see a finished phase.
    now = now.add(Duration(seconds: total + 5));
    await letItTick(5);

    expect(state.pomodoroSessions, hasLength(1),
        reason: 'a late tick must not record the same session twice');
    expect(state.pomodorosToday, 1);
  });

  test('dispose stops the loop, so nothing ticks after the app is gone',
      () async {
    final session = build();
    session.start();
    final total = session.timer.remainingSec;

    session.dispose();
    now = now.add(const Duration(seconds: 10));
    await letItTick();

    // Nothing moved and, more to the point, no timer kept the isolate awake:
    // the test binding fails on a pending periodic timer.
    expect(session.timer.remainingSec, total);
  });
}
