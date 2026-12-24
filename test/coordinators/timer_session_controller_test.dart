import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';

/// Seam B: the timer coordinator's own public API.
void main() {
  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late RecordingReminderGateway reminders;
  late AppSessionState state;
  late List<String> snacks;
  late List<AppSettings> appliedSettings;

  setUp(() {
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    reminders = RecordingReminderGateway();
    state = AppSessionState();
    snacks = [];
    appliedSettings = [];
  });

  TimerSessionController build() {
    final hooks = SessionHooks(
      onChanged: () {},
      refreshWidgets: () async {},
      showSnack: snacks.add,
      showSnackBar: (_) {},
      scheduleCloudSync: () {},
      syncStreakRiskReminder: () async {},
      navigatorContext: () => null,
      updateSettings: (updated) async {
        appliedSettings.add(updated);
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
    );
  }

  test('a completed session is stored and counted once', () async {
    final timer = build();

    await timer.recordPomodoroSession(durationMinutes: 25);

    expect(state.pomodoroSessions, hasLength(1));
    expect(state.pomodorosToday, 1);
    expect(state.focusMinutesToday, 25);
    expect(state.settings.totalPomodoros, 1);
    expect((await data.getAllPomodoroSessions()).single.durationMinutes, 25);
  });

  test('a session for another day leaves today counters alone', () async {
    final timer = build();

    await timer.recordPomodoroSession(
      durationMinutes: 25,
      dateKey: '2020-01-01',
    );

    expect(state.pomodorosToday, 0);
    expect(state.focusMinutesToday, 0);
    expect(state.settings.totalPomodoros, 1);
  });

  test('starting a running timer mutes hourly reminders past its end',
      () async {
    final timer = build();

    timer.updateFloatingTimer(
      running: true,
      remainingSec: 300,
      phaseLabel: 'focus',
      taskLabel: 'Ship',
    );
    await Future<void>.delayed(Duration.zero);

    expect(reminders.scheduleCount, 1);
    expect(reminders.lastMuteUntil, isNotNull);
    expect(state.activeTimerRunning, isTrue);
    expect(state.activeTimerRemainingSec, 300);
  });

  test('suppressHourlyUntil passes the busy hours of today events', () async {
    state.todayCalendarEvents = [
      CalendarEventItem(
        id: 'ev',
        title: 'Standup',
        date: '2020-01-01',
        startHour: 9,
        endHour: 11,
      ),
    ];
    final timer = build();

    await timer.suppressHourlyUntil(DateTime(2020, 1, 1, 12));

    expect(reminders.lastBusyHours, {9, 10});
  });

  test('a session is stamped with the hour it started, not the hour it '
      'ended', () async {
    final timer = build();
    final before = DateTime.now();

    await timer.recordPomodoroSession(durationMinutes: 25);

    final session = state.pomodoroSessions.single;
    final startedAt = DateTime.fromMillisecondsSinceEpoch(session.startedAt);
    expect(
      before.difference(startedAt).inMinutes,
      anyOf(25, 26),
      reason: 'startedAt must be the real start of the session',
    );
    expect(
      startedAt.hour,
      DateTime.now().subtract(const Duration(minutes: 25)).hour,
      reason: 'the logged hour is the hour the session actually happened',
    );
  });

  test('a session that crosses midnight is filed under the day it started '
      'and the hour it started', () {
    final window = pomodoroSessionWindow(DateTime(2026, 12, 25, 0, 15), 25);

    expect(window.startedAt, DateTime(2026, 12, 24, 23, 50));
    expect(window.dateKey, '2026-12-24');
    expect(window.startedAt.hour, 23);
  });

  test('a session inside one day keeps that day and hour', () {
    final window = pomodoroSessionWindow(DateTime(2026, 12, 24, 21, 30), 25);

    expect(window.startedAt, DateTime(2026, 12, 24, 21, 5));
    expect(window.dateKey, '2026-12-24');
  });

  test('adaptive pomodoro tuning goes through settings', () async {
    final timer = build();

    await timer.applyAdaptivePomodoro(50, 10);

    expect(state.settings.focusMinutes, 50);
    expect(state.settings.shortBreakMinutes, 10);
    expect(appliedSettings, hasLength(1));
    expect(snacks.single, contains('50'));
  });
}
