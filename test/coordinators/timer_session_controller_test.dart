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
      // A fixed clock: these tests reason about which day a session lands in,
      // and the real clock would make them fail when the suite runs just after
      // midnight, which is exactly when a 25 minute session crosses the day.
      clock: () => DateTime(2026, 12, 24, 22, 30),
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
    // Same fixed clock the controller uses.
    final before = DateTime(2026, 12, 24, 22, 30);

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
      before.subtract(const Duration(minutes: 25)).hour,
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

  test('a check-in for a session that crosses midnight lands on the day and '
      'slot it started in', () {
    // 23:40 to 00:05: the start hour is still 23, but the day has rolled over.
    final target = sessionCheckinTarget(
      endedAt: DateTime(2026, 12, 25, 0, 5),
      minutes: 25,
      startHour: 8,
      interval: 1,
    );

    expect(target.dateKey, '2026-12-24');
    expect(target.hour, 23);
  });

  test('a check-in for a session inside one day stays on that day', () {
    final target = sessionCheckinTarget(
      endedAt: DateTime(2026, 12, 24, 21, 30),
      minutes: 25,
      startHour: 8,
      interval: 1,
    );

    expect(target.dateKey, '2026-12-24');
    expect(target.hour, 21);
  });

  test('a check-in for a session before the day window keeps its real hour',
      () {
    final target = sessionCheckinTarget(
      endedAt: DateTime(2026, 12, 24, 7, 55),
      minutes: 25,
      startHour: 8,
      interval: 1,
    );

    expect(target.dateKey, '2026-12-24');
    expect(target.hour, 7);
  });

  test('a two hour slot that crosses midnight keeps the day it started', () {
    final target = sessionCheckinTarget(
      endedAt: DateTime(2026, 12, 25, 0, 10),
      minutes: 30,
      startHour: 8,
      interval: 2,
    );

    expect(target.dateKey, '2026-12-24');
    expect(target.hour, 22);
  });

  test('adaptive pomodoro tuning goes through settings', () async {
    final timer = build();

    await timer.applyAdaptivePomodoro(50, 10);

    expect(state.settings.focusMinutes, 50);
    expect(state.settings.shortBreakMinutes, 10);
    expect(appliedSettings, hasLength(1));
    expect(snacks.single, contains('50'));
  });

  test('a session split across two subtasks credits each its own minutes',
      () async {
    final timer = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Learn',
        category: 'study',
        targetHours: 10,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A'),
          GoalMilestone(id: 'mB', goalId: 'g1', text: 'B'),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    await timer.recordPomodoroSession(
      durationMinutes: 50,
      goalId: 'g1',
      milestoneId: 'mB',
      segments: [
        PomodoroSegment(goalId: 'g1', milestoneId: 'mA', minutes: 10),
        PomodoroSegment(goalId: 'g1', milestoneId: 'mB', minutes: 40),
      ],
    );

    final goal = (await data.getAllGoals()).single;
    expect(goal.totalLoggedMinutes, 50);
    expect(goal.milestones.firstWhere((m) => m.id == 'mA').spentMinutes, 10);
    expect(goal.milestones.firstWhere((m) => m.id == 'mB').spentMinutes, 40);
    expect(state.pomodoroSessions.single.segments, hasLength(2));
  });

  test('the issue example: 10m A + 40m B then 40m B is 10m A and 80m B',
      () async {
    final timer = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Learn',
        category: 'study',
        targetHours: 10,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A'),
          GoalMilestone(id: 'mB', goalId: 'g1', text: 'B'),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    await timer.recordPomodoroSession(
      durationMinutes: 50,
      goalId: 'g1',
      milestoneId: 'mB',
      segments: [
        PomodoroSegment(goalId: 'g1', milestoneId: 'mA', minutes: 10),
        PomodoroSegment(goalId: 'g1', milestoneId: 'mB', minutes: 40),
      ],
    );
    await timer.recordPomodoroSession(
      durationMinutes: 40,
      goalId: 'g1',
      milestoneId: 'mB',
      segments: [
        PomodoroSegment(goalId: 'g1', milestoneId: 'mB', minutes: 40),
      ],
    );

    final goal = (await data.getAllGoals()).single;
    expect(goal.totalLoggedMinutes, 90);
    expect(goal.milestones.firstWhere((m) => m.id == 'mA').spentMinutes, 10);
    expect(goal.milestones.firstWhere((m) => m.id == 'mB').spentMinutes, 80);
  });

  test('a session that switched to another goal credits both goals',
      () async {
    final timer = build();
    await data.upsertGoal(
      Goal(id: 'g1', title: 'One', category: 'work', targetHours: 10),
    );
    await data.upsertGoal(
      Goal(id: 'g2', title: 'Two', category: 'work', targetHours: 10),
    );
    state.goals = await data.getAllGoals();

    await timer.recordPomodoroSession(
      durationMinutes: 50,
      goalId: 'g2',
      segments: [
        PomodoroSegment(goalId: 'g1', minutes: 20),
        PomodoroSegment(goalId: 'g2', minutes: 30),
      ],
    );

    final goals = await data.getAllGoals();
    expect(goals.firstWhere((g) => g.id == 'g1').totalLoggedMinutes, 20);
    expect(goals.firstWhere((g) => g.id == 'g2').totalLoggedMinutes, 30);
  });

  test('deleting a split session takes the minutes back off every subtask',
      () async {
    final timer = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Learn',
        category: 'study',
        targetHours: 10,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A'),
          GoalMilestone(id: 'mB', goalId: 'g1', text: 'B'),
        ],
      ),
    );
    state.goals = await data.getAllGoals();
    await timer.recordPomodoroSession(
      durationMinutes: 50,
      goalId: 'g1',
      milestoneId: 'mB',
      segments: [
        PomodoroSegment(goalId: 'g1', milestoneId: 'mA', minutes: 10),
        PomodoroSegment(goalId: 'g1', milestoneId: 'mB', minutes: 40),
      ],
    );

    await timer.deletePomodoroSession(state.pomodoroSessions.single);

    final goal = (await data.getAllGoals()).single;
    expect(goal.totalLoggedMinutes, 0);
    expect(goal.milestones.every((m) => m.spentMinutes == 0), isTrue);
    expect(state.pomodoroSessions, isEmpty);
  });
}
