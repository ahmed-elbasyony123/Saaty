import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Starting a fresh set at round 1 (#171).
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
    now = DateTime(2026, 12, 27, 11);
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
      feedback: NoopTimerFeedback(),
      alarm: NoopPomodoroAlarm(),
    );
  }

  test('the counter goes back to round 1 and nothing else moves', () async {
    final session = build();
    addTearDown(session.dispose);
    state.settings = state.settings.copyWith(pomodoroRounds: 4);

    session.startFocusSessionNow();
    // Two rounds done, the third in progress.
    session.debugSetFocusDoneInCycle(2);
    final remainingBefore = session.remainingSec;
    final phaseBefore = session.phase;

    await session.startNewSet();

    expect(session.focusDoneInCycle, 0);
    expect(session.phase, phaseBefore);
    expect(session.running, isTrue);
    expect(
      session.remainingSec,
      remainingBefore,
      reason: 'the running session keeps its own clock',
    );
    expect(state.pomodoroSessions, isEmpty);
  });

  test('a session that finishes after the reset is recorded as round 1',
      () async {
    final session = build();
    addTearDown(session.dispose);

    session.startFocusSessionNow();
    session.debugSetFocusDoneInCycle(2);
    await session.startNewSet();
    await session.endSession();

    expect(state.pomodoroSessions.single.durationMinutes, greaterThan(0));
    expect(session.focusDoneInCycle, 1, reason: 'round 1 is done, round 2 next');
  });
}
