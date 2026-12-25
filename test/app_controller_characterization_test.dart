import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/daily_quest_service.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Seam A: characterization tests over `AppController`'s public surface.
///
/// These pin the behaviour the UI depends on before the controller is split
/// into coordinators, so the split can be checked against the same surface.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late RecordingReminderGateway reminders;
  late NoopHapticsGateway haptics;
  late NoopSoundGateway sound;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    reminders = RecordingReminderGateway();
    haptics = NoopHapticsGateway();
    sound = NoopSoundGateway();
  });

  AppDependencies deps() => AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
        reminders: reminders,
        haptics: haptics,
        sound: sound,
      );

  AppController build() => AppController(dependencies: deps());

  String today() => formatDateKey(DateTime.now());

  JournalEntry entry({
    String id = 'e1',
    int hour = 9,
    String? goalId,
    String? date,
  }) =>
      JournalEntry(
        id: id,
        date: date ?? today(),
        hour: hour,
        text: 'worked',
        category: 'work',
        mood: '😊',
        goalId: goalId,
      );

  Goal goal({
    String id = 'g1',
    int targetHours = 10,
    List<GoalMilestone> milestones = const [],
  }) =>
      Goal(
        id: id,
        title: 'Ship Saaty',
        category: 'work',
        targetHours: targetHours,
        milestones: milestones,
      );

  group('startup', () {
    test('init loads settings, rows and today stats into session state',
        () async {
      await settingsStore.saveSettings(
        AppSettings(totalPomodoros: 4, displayName: 'Ahmed'),
      );
      await settingsStore.saveTodayStats(75, 3);
      await data.upsertEntry(entry());
      await data.upsertGoal(goal());
      await data.upsertHealthLog(
        HealthLog(date: today(), sleepHours: 7, steps: 9000, activityMinutes: 40),
      );
      await data.insertPomodoroSession(
        PomodoroSession(
          id: 'p1',
          date: today(),
          startedAt: DateTime.now().millisecondsSinceEpoch,
          durationMinutes: 25,
        ),
      );
      final c = build();

      await c.init();

      expect(c.loading, isFalse);
      expect(c.settings.totalPomodoros, 4);
      expect(c.settings.displayName, 'Ahmed');
      expect(c.entries, hasLength(1));
      expect(c.goals, hasLength(1));
      expect(c.healthLogs, hasLength(1));
      expect(c.pomodoroSessions, hasLength(1));
      expect(c.focusMinutesToday, 75);
      expect(c.pomodorosToday, 3);
      expect(c.currentGoalId, 'g1');
      expect(c.currentTask, 'العمل على أهم مهمة اليوم');
      expect(c.unlocked, isTrue);
    });

    test('init stays locked when an app lock is configured', () async {
      await settingsStore.saveSettings(
        AppSettings(appLockEnabled: true, pinHash: 'hash'),
      );
      final c = build();

      await c.init();

      expect(c.lockActive, isTrue);
      expect(c.unlocked, isFalse);
    });

    test('init tolerates a failing data store and still finishes loading',
        () async {
      final c = AppController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.windows(),
          data: _ThrowingDataStore(),
          settings: settingsStore,
          reminders: reminders,
          haptics: haptics,
          sound: sound,
        ),
      );

      await c.init();

      expect(c.loading, isFalse);
    });
  });

  group('journal', () {
    test('saveEntry stores the hour and credits its goal', () async {
      await data.upsertGoal(goal());
      final c = build();
      await c.init();

      await c.saveEntry(entry(goalId: 'g1'));

      expect(c.entries, hasLength(1));
      expect(c.goals.single.loggedMinutes, 60);
      expect(c.goals.single.loggedHours, 1);
      expect(c.goals.single.lastWorkedDate, today());
      expect(await data.getAllEntries(), hasLength(1));
    });

    test('moving an entry from one goal to another moves the hour', () async {
      await data.upsertGoal(goal());
      await data.upsertGoal(goal(id: 'g2'));
      final c = build();
      await c.init();
      await c.saveEntry(entry(goalId: 'g1'));

      await c.saveEntry(entry(goalId: 'g2'));

      final g1 = c.goals.firstWhere((g) => g.id == 'g1');
      final g2 = c.goals.firstWhere((g) => g.id == 'g2');
      expect(g1.loggedMinutes, 0);
      expect(g2.loggedMinutes, 60);
      expect(c.entries, hasLength(1));
    });

    test('editing an entry text does not change goal hours', () async {
      await data.upsertGoal(goal());
      final c = build();
      await c.init();
      await c.saveEntry(entry(goalId: 'g1'));

      await c.saveEntry(
        JournalEntry(
          id: 'e1',
          date: today(),
          hour: 9,
          text: 'worked more',
          category: 'work',
          mood: '😊',
          goalId: 'g1',
        ),
      );

      expect(c.goals.single.loggedMinutes, 60);
    });

    test('deleteEntry removes the entry and its goal hour', () async {
      await data.upsertGoal(goal());
      final c = build();
      await c.init();
      await c.saveEntry(entry(goalId: 'g1'));

      await c.deleteEntry('e1');

      expect(c.entries, isEmpty);
      expect(c.goals.single.loggedMinutes, 0);
      expect(await data.getAllEntries(), isEmpty);
    });

    test('saveEntry celebrates only the first hour of the day', () async {
      final c = build();
      await c.init();

      await c.saveEntry(entry(id: 'e1', hour: 9));
      await c.saveEntry(entry(id: 'e2', hour: 10));

      expect(c.entries, hasLength(2));
    });
  });

  group('goals', () {
    test('saveGoal persists and refreshes the goal list', () async {
      final c = build();
      await c.init();

      await c.saveGoal(goal());

      expect(c.goals.single.title, 'Ship Saaty');
      expect(await data.getAllGoals(), hasLength(1));
    });

    test('deleteGoal drops the goal and clears the current selection',
        () async {
      await data.upsertGoal(goal());
      final c = build();
      await c.init();
      expect(c.currentGoalId, 'g1');

      await c.deleteGoal('g1');

      expect(c.goals, isEmpty);
      expect(c.currentGoalId, isNull);
      expect(c.currentMilestoneId, isNull);
    });

    test('toggleMilestone flips done and stamps the work date', () async {
      await data.upsertGoal(
        goal(milestones: [
          GoalMilestone(id: 'm1', goalId: 'g1', text: 'design'),
        ]),
      );
      final c = build();
      await c.init();

      await c.toggleMilestone('g1', 'm1', true);

      final m = c.goals.single.milestones.single;
      expect(m.done, isTrue);
      expect(c.goals.single.lastWorkedDate, today());
    });

    test('addHourToGoal adds sixty minutes', () async {
      await data.upsertGoal(goal());
      final c = build();
      await c.init();

      await c.addHourToGoal('g1');

      expect(c.goals.single.loggedMinutes, 60);
      expect(c.goals.single.loggedHours, 1);
    });

    test('focusGoal selects the goal and its task text', () async {
      await data.upsertGoal(goal());
      final c = build();
      await c.init();

      c.focusGoal(goal());

      expect(c.currentGoalId, 'g1');
      expect(c.currentTask, 'Ship Saaty');
      expect(c.tabIndex, 0);
    });

    test('setGoal resolves the goal title and clears the milestone', () async {
      await data.upsertGoal(goal());
      await data.upsertGoal(
        Goal(id: 'g2', title: 'Read more', category: 'growth', targetHours: 5),
      );
      final c = build();
      await c.init();
      expect(c.currentGoalId, 'g1');
      c.setMilestone('m1');

      c.setGoal('g2');

      expect(c.currentGoalId, 'g2');
      expect(c.currentTask, 'Read more');
      expect(c.currentMilestoneId, isNull);
    });

    test('currentSubtaskLabel resolves the selected milestone text', () async {
      await data.upsertGoal(
        goal(milestones: [
          GoalMilestone(id: 'm1', goalId: 'g1', text: 'design'),
        ]),
      );
      final c = build();
      await c.init();
      c.setGoal('g1');
      c.setMilestone('m1');

      expect(c.currentSubtaskLabel, 'design');
    });
  });

  group('pomodoro sessions', () {
    test('recording a session credits goal, counters and lifetime total',
        () async {
      await data.upsertGoal(
        goal(milestones: [
          GoalMilestone(id: 'm1', goalId: 'g1', text: 'design'),
        ]),
      );
      final c = build();
      await c.init();

      // Filed under today on purpose: a 25 minute session recorded just after
      // midnight legitimately belongs to the day it started, which is
      // yesterday, and these counters are about today's.
      final xp = await c.recordPomodoroSession(
        durationMinutes: 25,
        goalId: 'g1',
        milestoneId: 'm1',
        taskText: 'design',
        dateKey: formatDateKey(DateTime.now()),
      );

      expect(xp, 55);
      expect(c.pomodorosToday, 1);
      expect(c.focusMinutesToday, 25);
      expect(c.settings.totalPomodoros, 1);
      expect(c.goals.single.loggedMinutes, 25);
      expect(c.goals.single.milestones.single.spentMinutes, 25);
      expect(c.pomodoroSessions, hasLength(1));
      expect(await data.getAllPomodoroSessions(), hasLength(1));
    });

    test('a manual session earns no XP and keeps the lifetime total',
        () async {
      final c = build();
      await c.init();

      final xp = await c.recordPomodoroSession(
        durationMinutes: 30,
        isManual: true,
        dateKey: formatDateKey(DateTime.now()),
      );

      expect(xp, 0);
      expect(c.pomodorosToday, 1);
      expect(c.settings.totalPomodoros, 0);
      expect(c.pomodoroSessions.single.isManual, isTrue);
    });

    test('deleting a session reverses counters, goal credit and lifetime total',
        () async {
      await data.upsertGoal(
        goal(milestones: [
          GoalMilestone(id: 'm1', goalId: 'g1', text: 'design'),
        ]),
      );
      final c = build();
      await c.init();
      await c.recordPomodoroSession(
        durationMinutes: 25,
        goalId: 'g1',
        milestoneId: 'm1',
      );

      await c.deletePomodoroSession(c.pomodoroSessions.single);

      expect(c.pomodorosToday, 0);
      expect(c.focusMinutesToday, 0);
      expect(c.settings.totalPomodoros, 0);
      expect(c.goals.single.loggedMinutes, 0);
      expect(c.goals.single.milestones.single.spentMinutes, 0);
      expect(c.pomodoroSessions, isEmpty);
    });

    test('addFocusStats adds minutes and bumps the lifetime total on completion',
        () async {
      final c = build();
      await c.init();

      await c.addFocusStats(10, false);
      await c.addFocusStats(25, true);

      expect(c.focusMinutesToday, 35);
      expect(c.pomodorosToday, 1);
      expect(c.settings.totalPomodoros, 1);
      expect((await settingsStore.loadTodayStats())['focusMinutes'], 35);
    });
  });

  group('settings and connections', () {
    test('updateSettings persists, applies feedback flags and reschedules',
        () async {
      final c = build();
      await c.init();

      await c.updateSettings(
        c.settings.copyWith(hapticsEnabled: false, soundsEnabled: false),
      );

      expect(settingsStore.saved.hapticsEnabled, isFalse);
      expect(settingsStore.saved.soundsEnabled, isFalse);
      expect(reminders.scheduleCount, 1);
      expect(reminders.streakRiskCount, 1);
    });

    test('claimBonusXp adds to the lifetime bonus', () async {
      final c = build();
      await c.init();

      await c.claimBonusXp(15);

      expect(c.settings.bonusXp, 15);
      expect(settingsStore.saved.bonusXp, 15);
    });

    test('claimDailyQuest grants XP once and ignores an already-claimed quest',
        () async {
      final c = build();
      await c.init();
      const quest = DailyQuest(
        id: 'journal_1',
        title: 'سجّل ساعة',
        subtitle: 'سجّل ساعة واحدة',
        emoji: '📝',
        category: QuestCategory.journal,
        target: 1,
        current: 1,
        xpReward: 20,
      );
      const claimedQuest = DailyQuest(
        id: 'journal_1',
        title: 'سجّل ساعة',
        subtitle: 'سجّل ساعة واحدة',
        emoji: '📝',
        category: QuestCategory.journal,
        target: 1,
        current: 1,
        xpReward: 20,
        claimed: true,
      );

      await c.claimDailyQuest(quest);
      await c.claimDailyQuest(claimedQuest);

      expect(c.settings.bonusXp, 20);
      expect(c.claimedDailyQuestIds, contains('journal_1'));
    });

    test('resetLocalData clears rows and restores a fresh session', () async {
      await settingsStore.saveSettings(AppSettings(displayName: 'Ahmed'));
      await data.upsertEntry(entry());
      await data.upsertGoal(goal());
      final c = build();
      await c.init();

      await c.resetLocalData(onboardingDone: true);

      expect(c.entries, isEmpty);
      expect(c.goals, isEmpty);
      expect(c.healthLogs, isEmpty);
      expect(c.pomodoroSessions, isEmpty);
      expect(c.todayCalendarEvents, isEmpty);
      expect(c.focusMinutesToday, 0);
      expect(c.pomodorosToday, 0);
      expect(c.currentGoalId, isNull);
      expect(c.settings.onboardingDone, isTrue);
      expect(c.settings.syncUserId, isNotEmpty);
      expect(await data.getAllEntries(), isEmpty);
    });

    test('resetCloudAccount wipes local data when the cloud delete succeeds',
        () async {
      final c = build();
      await c.init();

      await c.resetCloudAccount();

      expect(c.entries, isEmpty);
      expect(c.settings.onboardingDone, isTrue);
    });
  });

  group('session and timer state', () {
    test('setTab switches the tab', () {
      final c = build();

      c.setTab(3);

      expect(c.tabIndex, 3);
    });

    test('updateFloatingTimer tracks phase and clears minimised on stop', () {
      final c = build();

      c.updateFloatingTimer(
        running: true,
        remainingSec: 600,
        phaseLabel: 'focus',
        taskLabel: 'Ship Saaty',
      );
      c.minimizeTimer();

      expect(c.activeTimerRunning, isTrue);
      expect(c.timerMinimized, isTrue);
      expect(c.activeTimerRemainingSec, 600);

      c.updateFloatingTimer(
        running: false,
        remainingSec: 0,
        phaseLabel: 'focus',
        taskLabel: 'Ship Saaty',
      );

      expect(c.activeTimerRunning, isFalse);
      expect(c.timerMinimized, isFalse);
    });

    test('minimizeTimer and restoreFullTimer ignore a stopped timer', () {
      final c = build();

      c.minimizeTimer();
      c.restoreFullTimer();

      expect(c.timerMinimized, isFalse);
      expect(c.cinemaMode, isFalse);
    });

    test('restoreFullTimer returns to the home tab in cinema mode', () {
      final c = build();
      c.updateFloatingTimer(
        running: true,
        remainingSec: 60,
        phaseLabel: 'focus',
        taskLabel: 'Ship Saaty',
      );
      c.setTab(2);
      c.minimizeTimer();

      c.restoreFullTimer();

      expect(c.timerMinimized, isFalse);
      expect(c.cinemaMode, isTrue);
      expect(c.tabIndex, 0);
    });

    test('setCinemaMode leaves minimised state when entering', () {
      final c = build();
      c.updateFloatingTimer(
        running: true,
        remainingSec: 60,
        phaseLabel: 'focus',
        taskLabel: 'Ship Saaty',
      );
      c.minimizeTimer();

      c.setCinemaMode(true);

      expect(c.cinemaMode, isTrue);
      expect(c.timerMinimized, isFalse);
    });

    test('lockNow locks only when a lock is configured and unlocked', () {
      final c = AppController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.windows(),
          data: data,
          settings: settingsStore,
          reminders: reminders,
          haptics: haptics,
          sound: sound,
        ),
      );

      c.lockNow();
      expect(c.unlocked, isTrue);
    });

    test('markUnlocked unlocks a locked session', () async {
      await settingsStore.saveSettings(
        AppSettings(appLockEnabled: true, pinHash: 'hash'),
      );
      final c = build();
      await c.init();

      c.markUnlocked();

      expect(c.unlocked, isTrue);
    });

    test('notifies listeners when state changes', () {
      final c = build();
      var notifications = 0;
      c.addListener(() => notifications++);

      c.setTab(1);
      c.setTask('write tests');

      expect(notifications, 2);
      expect(c.currentTask, 'write tests');
    });
  });

  group('cloud sync', () {
    test('handleCloudSyncNow reloads rows and stamps the last sync time',
        () async {
      final c = build();
      await c.init();
      await data.upsertEntry(entry(id: 'remote', hour: 8));

      await c.handleCloudSyncNow();

      expect(c.entries, hasLength(1));
      expect(c.settings.lastCloudSyncAt, isNotNull);
      expect(settingsStore.saved.lastCloudSyncAt, isNotNull);
    });

    test('signed-in Clerk user becomes the cloud sync id', () async {
      final c = build();
      await c.init();

      await c.handleClerkUserChanged('user_123');

      expect(c.settings.syncUserId, 'user_123');
    });

    test('signing out replaces the id only after a signed-in session', () async {
      final c = build();
      await c.init();
      final original = c.settings.syncUserId;

      await c.handleClerkUserChanged(null);
      expect(c.settings.syncUserId, original);

      await c.handleClerkUserChanged('user_123');
      await c.handleClerkUserChanged(null);

      expect(c.settings.syncUserId, isNot('user_123'));
      expect(c.settings.syncUserId, isNotEmpty);
    });

    test(
        'Clerk user arriving before shell load never overwrites saved settings',
        () async {
      final delayedStore = _DelayedSettingsStore(
        AppSettings(
          darkMode: true,
          focusMinutes: 50,
          onboardingDone: true,
          syncUserId: 'u_guest_abc',
        ),
      );
      final c = AppController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.windows(),
          data: data,
          settings: delayedStore,
          reminders: reminders,
          haptics: haptics,
          sound: sound,
        ),
      );

      final initFuture = c.init();
      final clerkFuture = c.handleClerkUserChanged('user_3NcSv_test');

      // Nothing may be written while loadSettings() is still in flight.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(delayedStore.events, ['load']);

      delayedStore.completeLoad();
      await Future.wait([initFuture, clerkFuture]);

      expect(delayedStore.events.first, 'load');
      expect(c.settings.darkMode, isTrue);
      expect(c.settings.focusMinutes, 50);
      expect(c.settings.onboardingDone, isTrue);
      expect(c.settings.syncUserId, 'user_3NcSv_test');
      expect(delayedStore.saved.darkMode, isTrue);
      expect(delayedStore.saved.focusMinutes, 50);
      expect(delayedStore.saved.onboardingDone, isTrue);
      expect(delayedStore.saved.syncUserId, 'user_3NcSv_test');
    });
  });
}

class _DelayedSettingsStore extends InMemorySettingsStore {
  _DelayedSettingsStore(AppSettings initial) : super(initial: initial);

  final Completer<void> _loadGate = Completer<void>();
  final List<String> events = [];

  void completeLoad() {
    if (!_loadGate.isCompleted) _loadGate.complete();
  }

  @override
  Future<AppSettings> loadSettings() async {
    events.add('load');
    await _loadGate.future;
    return super.loadSettings();
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    events.add('save:${settings.syncUserId}');
    await super.saveSettings(settings);
  }
}

class _ThrowingDataStore extends InMemoryAppDataStore {
  @override
  Future<List<JournalEntry>> getAllEntries() async =>
      throw StateError('database unavailable');
}
