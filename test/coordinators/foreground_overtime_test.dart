import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/hard_mode_service.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Android foreground-service surface during overtime (#112).
///
/// The notification itself is native and cannot be drawn here, so what these
/// tests pin is the contract around it: the overtime flag the Dart side sends,
/// and the two notification actions that used to throw overtime away.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.saaty.app/hard_mode');

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late AppSessionState state;
  late DateTime now;
  late List<MethodCall> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    state = AppSessionState();
    now = DateTime(2026, 12, 25, 9, 0);
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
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

  test('the service is told the session can run past its end', () async {
    state.settings = state.settings.copyWith(
      overtimeEnabled: true,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    timer.start();

    final sent = calls.where((c) => c.method == 'startForegroundTimer');
    expect(sent, isNotEmpty);
    final args = sent.last.arguments as Map;
    expect(args['overtime'], isTrue);
    expect(args['endTimeMs'], isNotNull);
  });

  test('with overtime off the service is told so', () async {
    state.settings = state.settings.copyWith(
      overtimeEnabled: false,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    timer.start();

    final args = calls
        .lastWhere((c) => c.method == 'startForegroundTimer')
        .arguments as Map;
    expect(args['overtime'], isFalse);
  });

  test('pausing from the notification keeps the overtime number', () async {
    state.settings = state.settings.copyWith(
      overtimeEnabled: true,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    timer.start();
    // Two minutes past the planned end.
    advance(state.settings.focusMinutes * 60 + 120);
    await timer.handleAppResumed();
    expect(timer.remainingSec, lessThan(0));

    await writeAction({
      'action': 'pause',
      'remainingSec': -120,
      'endTimeMs': 0,
      'ts': now.millisecondsSinceEpoch,
    });
    expect(await timer.consumeForegroundTimerAction(), isTrue);

    // Not clamped back to one second: the session is two minutes into overtime
    // and the paused number has to say so.
    expect(timer.remainingSec, -120);
    expect(timer.running, isFalse);
  });

  test('resuming from the notification restores a running overtime session',
      () async {
    state.settings = state.settings.copyWith(
      overtimeEnabled: true,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    timer.start();
    advance(state.settings.focusMinutes * 60 + 120);
    await timer.handleAppResumed();

    // The service's anchor is in the past during overtime, which is exactly
    // what the count-up runs from. It used to be treated as a stale resume and
    // ignored, leaving the app paused while the notification ran on.
    final endMs = now.subtract(const Duration(seconds: 120)).millisecondsSinceEpoch;
    await writeAction({
      'action': 'resume',
      'remainingSec': -120,
      'endTimeMs': endMs,
      'ts': now.millisecondsSinceEpoch,
    });
    expect(await timer.consumeForegroundTimerAction(), isTrue);
    expect(timer.running, isTrue);
    expect(timer.remainingSec, lessThan(0));
  });

  test('a stale resume from a countdown is still ignored', () async {
    state.settings = state.settings.copyWith(
      overtimeEnabled: false,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    timer.start();
    advance(60);

    final endMs = now.subtract(const Duration(seconds: 5)).millisecondsSinceEpoch;
    await writeAction({
      'action': 'resume',
      'remainingSec': 10,
      'endTimeMs': endMs,
      'ts': now.millisecondsSinceEpoch,
    });
    expect(await timer.consumeForegroundTimerAction(), isFalse);
  });

  test('the channel carries the extra under the name the service reads',
      () async {
    // The Kotlin side reads `args["overtime"]` and hands it on as
    // EXTRA_OVERTIME. A rename on either side breaks overtime silently, so the
    // key is pinned here.
    state.settings = state.settings.copyWith(
      overtimeEnabled: true,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    timer.start();
    final args = calls
        .lastWhere((c) => c.method == 'startForegroundTimer')
        .arguments as Map;
    expect(args.keys, contains('overtime'));
    expect(args['overtime'], isA<bool>());
    expect(args['totalSec'], timer.sessionTotalSec);
  });

  test('HardModeService forwards the flag without a controller', () async {
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.android(),
      data: InMemoryAppDataStore(),
      settings: InMemorySettingsStore(),
      reminders: RecordingReminderGateway(),
    );
    await HardModeService.startForegroundTimer(
      endTimeEpochMs: 123456,
      title: 't',
      body: 'b',
      totalSec: 1500,
      overtime: true,
    );
    final args = calls.last.arguments as Map;
    expect(args['overtime'], isTrue);
    expect(args['totalSec'], 1500);
  });

  test('backgrounding while counting down passes overtime: false to the service '
      '(#154)', () async {
    state.settings = state.settings.copyWith(
      overtimeEnabled: true,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    addTearDown(timer.dispose);
    timer.start();

    final fgArgs = calls
        .lastWhere((c) => c.method == 'startForegroundTimer')
        .arguments as Map;
    expect(fgArgs['overtime'], isTrue);

    advance(60);
    await timer.handleAppPaused();
    final bgArgs = calls
        .lastWhere((c) => c.method == 'startForegroundTimer')
        .arguments as Map;
    expect(bgArgs['overtime'], isFalse);

    // Returning before zero re-enables overtime on the foreground service.
    advance(60);
    await timer.handleAppResumed();
    final resumedArgs = calls
        .lastWhere((c) => c.method == 'startForegroundTimer')
        .arguments as Map;
    expect(resumedArgs['overtime'], isTrue);
  });

  test('backgrounding while already in foreground overtime stops the service '
      '(#154)', () async {
    state.settings = state.settings.copyWith(
      overtimeEnabled: true,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    addTearDown(timer.dispose);
    timer.start();
    advance(state.settings.focusMinutes * 60 + 30);
    await timer.handleAppResumed();
    calls.clear();

    await timer.handleAppPaused();
    expect(
      calls.any((c) => c.method == 'stopForegroundTimer'),
      isTrue,
      reason: 'the lock-screen chronometer must not keep counting up in the '
          'background',
    );
    expect(calls.any((c) => c.method == 'startForegroundTimer'), isFalse);
  });

  test('shade resume from before zero whose end passed while backgrounded does '
      'not absorb the gap as overtime (#154)', () async {
    state.settings = state.settings.copyWith(
      overtimeEnabled: true,
      foregroundTimerServiceEnabled: true,
    );
    final timer = build();
    addTearDown(timer.dispose);
    timer.start();
    final plannedEndMs = timer.endTimeEpochMs!;
    advance(60);
    await timer.handleAppPaused();

    // User resumed in shade while still before zero, then left app for 10h.
    await writeAction({
      'action': 'resume',
      'remainingSec': state.settings.focusMinutes * 60 - 60,
      'endTimeMs': plannedEndMs,
      'ts': now.millisecondsSinceEpoch,
    });
    advance(10 * 3600);
    await timer.handleAppResumed();

    expect(timer.running, isFalse);
    final row = state.pomodoroSessions.single;
    expect(row.durationMinutes, state.settings.focusMinutes);
    expect(row.plannedMinutes, state.settings.focusMinutes);
    expect(row.endedReason, 'completed');
  });
}
