import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/journal_goals_controller.dart';
import 'package:saaty_journal/state/coordinators/reminder_coordinator.dart';
import 'package:saaty_journal/services/reminder_scheduler.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Seam B: the reminder coordinator's own public API.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late RecordingReminderGateway reminders;
  late AppSessionState state;
  late int changed;
  late List<({int? hour, String? dateKey})> openedCheckins;
  late int recapRequests;
  late ReminderCoordinator coordinator;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    reminders = RecordingReminderGateway();
    state = AppSessionState();
    changed = 0;
    openedCheckins = [];
    recapRequests = 0;
  });

  ReminderCoordinator build() {
    final hooks = SessionHooks(
      onChanged: () => changed++,
      refreshWidgets: () async {},
      showSnack: (_) {},
      showSnackBar: (_) {},
      scheduleCloudSync: () {},
      syncStreakRiskReminder: () async {},
      syncGoalDeadlineReminders: () async =>
          coordinator.syncGoalDeadlineReminders(),
      navigatorContext: () => null,
      updateSettings: (updated) async {
        state.settings = updated;
      },
      rescheduleReminders: () async {},
    );
    final journal = JournalGoalsController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
      ),
      state: state,
      hooks: hooks,
    );
    coordinator = ReminderCoordinator(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
        reminders: reminders,
      ),
      state: state,
      hooks: hooks,
      journal: journal,
      openCheckinSheet: (context, {hour, dateKey}) =>
          openedCheckins.add((hour: hour, dateKey: dateKey)),
      onOpenRecap: () => recapRequests++,
    );
    return coordinator;
  }

  test('starting background reminders wires the callbacks once', () async {
    final coordinator = build();

    await coordinator.startBackgroundReminders();

    expect(reminders.initializeCount, 1);
    expect(reminders.scheduleCount, 1);
    expect(reminders.streakRiskCount, 1);
  });

  test('the first reminder round mutes the next 65 minutes', () async {
    final coordinator = build();
    final before = DateTime.now().add(const Duration(minutes: 64));

    await coordinator.startBackgroundReminders();

    expect(reminders.lastMuteUntil!.isAfter(before), isTrue);
  });

  test('the streak reminder sees today activity from completed sessions only',
      () async {
    final now = DateTime.now();
    await data.upsertEntry(
      JournalEntry(
        id: 'e1',
        date: formatDateKey(now),
        hour: 9,
        text: 'worked',
        category: 'work',
        mood: '😊',
      ),
    );
    state.entries = await data.getAllEntries();
    final coordinator = build();

    await coordinator.syncStreakRiskReminder();
    expect(reminders.lastHasActivityToday, isFalse);

    await data.insertPomodoroSession(
      PomodoroSession(
        id: 'p1',
        date: formatDateKey(now),
        startedAt: now.millisecondsSinceEpoch,
        durationMinutes: 25,
        endedReason: PomodoroSession.reasonCompleted,
        xpEarned: 55,
      ),
    );
    state.pomodoroSessions = await data.getAllPomodoroSessions();

    await coordinator.syncStreakRiskReminder();
    expect(reminders.lastHasActivityToday, isTrue);
  });

  test('a focus deep link opens the timer and can start it', () async {
    final coordinator = build();

    coordinator.handleWidgetUri(Uri.parse('saaty://focus/start'));

    expect(state.tabIndex, 0);
    expect(state.timerMinimized, isFalse);
    expect(state.autoStartPomodoroSignal, 1);
    expect(changed, greaterThan(0));
  });

  test('overlay import is a no-op where overlays are unsupported', () async {
    final coordinator = build();

    expect(await coordinator.importPendingOverlayEntries(), 0);
  });

  test('rescheduling re-runs the hourly and streak reminders', () async {
    final coordinator = build();

    await coordinator.rescheduleRemindersNow();

    expect(reminders.scheduleCount, 1);
    expect(reminders.streakRiskCount, 1);
    expect(reminders.goalDeadlineCount, 1);
  });

  test('the deadline reminder reads the goal list live on every tick', () async {
    final coordinator = build();
    final today = formatDateKey(DateTime.now());
    final at = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
      9,
      5,
    );
    state.goals = [
      Goal(
        id: 'g1',
        title: 'هدف',
        category: 'عمل',
        targetHours: 10,
        loggedMinutes: 120,
        deadline: today,
      ),
    ];
    final scheduler = ReminderScheduler();

    final before = scheduler.evaluate(
      await coordinator.readReminderInputs(),
      at: at,
    );
    expect(before.fire?.kind, ReminderKind.goalDeadline);

    // The goal is finished between two ticks: the 09:00 reminder must not fire.
    state.goals = [
      Goal(
        id: 'g1',
        title: 'هدف',
        category: 'عمل',
        targetHours: 10,
        loggedMinutes: 600,
        deadline: today,
      ),
    ];
    final after = scheduler.evaluate(
      await coordinator.readReminderInputs(),
      at: at.add(const Duration(seconds: 30)),
    );
    expect(after.fire?.kind, isNot(ReminderKind.goalDeadline));
  });

  test('saving a goal re-syncs the Android deadline schedule', () async {
    final coordinator = build();
    final today = formatDateKey(DateTime.now());

    await coordinator.startBackgroundReminders();
    expect(reminders.goalDeadlineCount, 1);
    expect(reminders.lastGoalDeadlineEnabled, isTrue);

    await coordinator.journal.saveGoal(
      Goal(
        id: 'g1',
        title: 'هدف',
        category: 'عمل',
        targetHours: 10,
        deadline: today,
      ),
    );

    expect(reminders.goalDeadlineCount, 2);
    expect(reminders.lastGoalDeadlines.single.goalId, 'g1');
    expect(reminders.lastGoalDeadlineHour, 9);
  });
}
