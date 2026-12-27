import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saaty's own reminders stay quiet while a focus session runs (#167).
///
/// The mute is the scheduler's existing `muteUntil`: a running focus phase sets
/// it to the end of the session, and pausing, finishing or a break lifts it.
/// The session's own cues are separate notification ids and never muted.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late AppSessionState state;
  late DateTime now;
  late RecordingReminderGateway reminders;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    state = AppSessionState();
    now = DateTime(2026, 12, 27, 10);
    reminders = RecordingReminderGateway();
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
        reminders: reminders,
      ),
      state: state,
      hooks: hooks,
      clock: () => now,
      tickInterval: const Duration(milliseconds: 10),
      feedback: NoopTimerFeedback(),
      alarm: NoopPomodoroAlarm(),
    );
  }

  Future<void> letItTick() async {
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }

  test('a running focus session mutes reminders until its end', () async {
    final session = build();
    addTearDown(session.dispose);

    session.start();
    await letItTick();

    expect(reminders.lastMuteUntil, isNotNull);
    expect(
      reminders.lastMuteUntil!.isAfter(now),
      isTrue,
      reason: 'the mute covers the rest of the session',
    );
    expect(
      reminders.lastMuteUntil!.isAfter(now.add(const Duration(minutes: 40))),
      isTrue,
    );
  });

  test('pausing lifts the mute', () async {
    final session = build();
    addTearDown(session.dispose);

    session.start();
    await letItTick();
    session.pause();
    await letItTick();

    expect(
      reminders.lastMuteUntil!.isAfter(now),
      isFalse,
      reason: 'a paused session does not silence the app',
    );
  });

  test('finishing the session lifts the mute', () async {
    final session = build();
    addTearDown(session.dispose);

    session.start();
    await letItTick();
    await session.endSession();
    await letItTick();

    expect(reminders.lastMuteUntil!.isAfter(now), isFalse);
  });

  test('a break does not mute anything', () async {
    final session = build();
    addTearDown(session.dispose);

    session.timer.advanceTo(PomodoroPhase.shortBreak, 300);
    session.start();
    await letItTick();

    expect(reminders.lastMuteUntil!.isAfter(now), isFalse);
  });
}
