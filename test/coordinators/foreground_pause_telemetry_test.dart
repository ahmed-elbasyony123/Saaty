import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A pause taken from the Android notification shade, measured (#127).
///
/// The notification's actions write the timer state directly, so a session
/// paused in the shade used to record `pause_count = 0`, `total_pause_sec = 0`
/// and one unbroken run that included the pause: measured values that describe
/// a session nobody had. These tests pin the telemetry the notification path
/// now feeds, and the instant it feeds it with.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.saaty.app/hard_mode');

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late AppSessionState state;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    state = AppSessionState();
    now = DateTime(2026, 12, 25, 9, 0);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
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
      clock: () => now,
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.android(),
        data: data,
        settings: settingsStore,
        reminders: RecordingReminderGateway(),
      ),
      state: state,
      hooks: hooks,
    );
  }

  void advance(int seconds) => now = now.add(Duration(seconds: seconds));

  Future<void> writeAction(Map<String, dynamic> action) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('saaty_fgs_timer_action', jsonEncode(action));
  }

  int plannedSec() => state.settings.focusMinutes * 60;

  test('a pause from the shade is measured where the user tapped it', () async {
    final timer = build();
    timer.start();
    advance(300);

    // The user taps pause in the shade now, and does not come back to the app
    // for another ten minutes.
    final pausedAt = now.millisecondsSinceEpoch;
    await writeAction({
      'action': 'pause',
      'remainingSec': plannedSec() - 300,
      'endTimeMs': 0,
      'ts': pausedAt,
    });
    advance(600);
    expect(await timer.consumeForegroundTimerAction(), isTrue);

    // Ten minutes later they tap resume, still in the shade.
    final resumedAt = now.millisecondsSinceEpoch;
    await writeAction({
      'action': 'resume',
      'remainingSec': plannedSec() - 300,
      'endTimeMs': resumedAt + (plannedSec() - 300) * 1000,
      'ts': resumedAt,
    });
    expect(await timer.consumeForegroundTimerAction(), isTrue);

    advance(600);
    await timer.completeCurrentPhase();

    final row = (await data.getAllPomodoroSessions()).single;
    expect(row.pauseCount, 1);
    // The ten minutes the app spent away, not the zero a consumption-time
    // reading would have produced.
    expect(row.totalPauseSec, 600);
    expect(row.timeToFirstPauseSec, 300);
    // Two measured runs of ten minutes each; neither includes the pause, so the
    // longest is not the whole seventeen-minute stretch.
    expect(row.longestFocusSec, 600);
  });

  test('an action with no stamp falls back to the moment it is consumed',
      () async {
    final timer = build();
    timer.start();
    advance(300);

    // An older service build wrote no `ts`. The pause is then measured where
    // the app noticed it: the old behaviour, rather than a crash or a zero.
    await writeAction({
      'action': 'pause',
      'remainingSec': plannedSec() - 300,
      'endTimeMs': 0,
    });
    expect(await timer.consumeForegroundTimerAction(), isTrue);
    advance(120);
    final resumedAt = now.millisecondsSinceEpoch;
    await writeAction({
      'action': 'resume',
      'remainingSec': plannedSec() - 300,
      'endTimeMs': resumedAt + (plannedSec() - 300) * 1000,
    });
    expect(await timer.consumeForegroundTimerAction(), isTrue);

    advance(600);
    await timer.completeCurrentPhase();

    final row = (await data.getAllPomodoroSessions()).single;
    expect(row.pauseCount, 1);
    expect(row.totalPauseSec, 120);
  });

  test('a stamp from the future is not trusted', () async {
    final timer = build();
    timer.start();
    advance(300);

    await writeAction({
      'action': 'pause',
      'remainingSec': plannedSec() - 300,
      'endTimeMs': 0,
      'ts': now.add(const Duration(minutes: 5)).millisecondsSinceEpoch,
    });
    expect(await timer.consumeForegroundTimerAction(), isTrue);

    // The pause was recorded, and the run before it ends at the consumption
    // time, so the future stamp cannot stretch the measured run past it.
    final resumedAt = now.millisecondsSinceEpoch;
    await writeAction({
      'action': 'resume',
      'remainingSec': plannedSec() - 300,
      'endTimeMs': resumedAt + (plannedSec() - 300) * 1000,
      'ts': resumedAt,
    });
    expect(await timer.consumeForegroundTimerAction(), isTrue);

    advance(600);
    await timer.completeCurrentPhase();

    final row = (await data.getAllPomodoroSessions()).single;
    expect(row.pauseCount, 1);
    expect(row.longestFocusSec, 600);
    expect(row.totalPauseSec, 0);
  });

  test('an overtime pause from the shade keeps the number and is counted',
      () async {
    state.settings = state.settings.copyWith(
      overtimeEnabled: true,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    timer.start();
    advance(plannedSec() + 120);
    await timer.handleAppResumed();

    final pausedAt = now.millisecondsSinceEpoch;
    await writeAction({
      'action': 'pause',
      'remainingSec': -120,
      'endTimeMs': 0,
      'ts': pausedAt,
    });
    expect(await timer.consumeForegroundTimerAction(), isTrue);
    // #112's guarantee survives the telemetry call: two minutes of overtime is
    // still two minutes, not one second.
    expect(timer.remainingSec, -120);

    advance(60);
    final resumedAt = now.millisecondsSinceEpoch;
    await writeAction({
      'action': 'resume',
      'remainingSec': -120,
      'endTimeMs': resumedAt - 120000,
      'ts': resumedAt,
    });
    expect(await timer.consumeForegroundTimerAction(), isTrue);
    expect(timer.running, isTrue);
    expect(timer.remainingSec, lessThan(0));
  });
}
