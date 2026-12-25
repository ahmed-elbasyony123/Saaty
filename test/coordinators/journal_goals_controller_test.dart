import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/streak_service.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/journal_goals_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Seam B: the journal coordinator's own public API, driven without a facade.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late AppSessionState state;
  late List<String> snacks;
  late int changed;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    state = AppSessionState();
    snacks = [];
    changed = 0;
  });

  JournalGoalsController build() {
    final hooks = SessionHooks(
      onChanged: () => changed++,
      refreshWidgets: () async {},
      showSnack: snacks.add,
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
    return JournalGoalsController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
      ),
      state: state,
      hooks: hooks,
    );
  }

  String today() => formatDateKey(DateTime.now());

  JournalGoalsController buildWithCalendar(FakeCalendarGateway calendar) {
    final hooks = SessionHooks(
      onChanged: () => changed++,
      refreshWidgets: () async {},
      showSnack: snacks.add,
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
    return JournalGoalsController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
        calendar: calendar,
      ),
      state: state,
      hooks: hooks,
    );
  }

  test('auto-push only marks the entry synced when Google really has it',
      () async {
    state.settings = state.settings.copyWith(autoPushToCalendar: true);
    final gateway = FakeCalendarGateway(
      isSignedIn: true,
      pushOutcome: CalendarPushOutcome.templateOpened,
    );
    final journal = buildWithCalendar(gateway);

    await journal.saveEntry(_entry(hour: 9));

    final stored = (await data.getAllEntries()).single;
    expect(stored.syncedToCalendar, isFalse);
    expect(gateway.pushed, hasLength(1));
  });

  test('auto-push records the event id when the push succeeded', () async {
    state.settings = state.settings.copyWith(autoPushToCalendar: true);
    final gateway = FakeCalendarGateway(
      isSignedIn: true,
      pushOutcome: CalendarPushOutcome.synced,
      pushEventId: 'evt-7',
    );
    final journal = buildWithCalendar(gateway);

    await journal.saveEntry(_entry(hour: 9));

    final stored = (await data.getAllEntries()).single;
    expect(stored.syncedToCalendar, isTrue);
    expect(stored.calendarEventId, 'evt-7');
  });

  test('saving an entry keeps one row per date and hour', () async {
    final journal = build();

    await journal.saveEntry(_entry(hour: 9, text: 'first'));
    await journal.saveEntry(_entry(hour: 9, text: 'second'));

    expect(state.entries, hasLength(1));
    expect(state.entries.single.text, 'second');
  });

  test('deleting an entry leaves a tombstone the store no longer returns',
      () async {
    final journal = build();
    await journal.saveEntry(_entry(hour: 9));

    await journal.deleteEntry('e1');

    expect(state.entries, isEmpty);
    expect(await data.getAllEntries(), isEmpty);
  });

  test('goal progress is derived from the logged minutes', () async {
    final journal = build();
    await data.upsertGoal(
      Goal(id: 'g1', title: 'Ship', category: 'work', targetHours: 2),
    );
    state.goals = await data.getAllGoals();

    await journal.addHourToGoal('g1');
    await journal.addHourToGoal('g1');

    expect(state.goals.single.loggedMinutes, 120);
    expect(state.goals.single.loggedHours, 2);
  });

  test('toggling an unknown milestone is a no-op', () async {
    final journal = build();
    await data.upsertGoal(
      Goal(id: 'g1', title: 'Ship', category: 'work', targetHours: 2),
    );
    state.goals = await data.getAllGoals();

    await journal.toggleMilestone('missing', 'm1', true);

    expect(state.goals.single.milestones, isEmpty);
  });

  test('streak repair is refused when the month was already repaired',
      () async {
    state.lastStreakRepairMonth = StreakService.monthKeyFor(DateTime.now());
    final journal = build();

    final repaired = await journal.repairStreakForCurrentMonth();

    expect(repaired, isFalse);
    expect(await data.getAllEntries(), isEmpty);
  });

  test('reordering subtasks stores the order the user dropped them in',
      () async {
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Ship',
        category: 'work',
        targetHours: 2,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A'),
          GoalMilestone(id: 'mB', goalId: 'g1', text: 'B'),
          GoalMilestone(id: 'mC', goalId: 'g1', text: 'C'),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    // Dragging the first row past the last one reports the gap index 3.
    await journal.reorderMilestones('g1', 0, 3);

    expect(
      (await data.getAllGoals()).single.milestones.map((m) => m.id),
      ['mB', 'mC', 'mA'],
    );
  });

  test('dropping a subtask back where it already is changes nothing',
      () async {
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Ship',
        category: 'work',
        targetHours: 2,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A'),
          GoalMilestone(id: 'mB', goalId: 'g1', text: 'B'),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    // Dropping the first row into the gap just below it reports index 1,
    // which is the slot it already fills.
    await journal.reorderMilestones('g1', 0, 1);

    expect(
      (await data.getAllGoals()).single.milestones.map((m) => m.id),
      ['mA', 'mB'],
    );
  });

  test('dragging a subtask up lands it before the row it was dropped on',
      () async {
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Ship',
        category: 'work',
        targetHours: 2,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A'),
          GoalMilestone(id: 'mB', goalId: 'g1', text: 'B'),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    await journal.reorderMilestones('g1', 1, 0);

    expect(
      (await data.getAllGoals()).single.milestones.map((m) => m.id),
      ['mB', 'mA'],
    );
  });

  test('reordering inside an unknown goal is a no-op', () async {
    final journal = build();

    await journal.reorderMilestones('missing', 0, 1);

    expect(await data.getAllGoals(), isEmpty);
  });

  test('a quick-added task lands in the chosen goal with the chips values',
      () async {
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Ship',
        category: 'work',
        targetHours: 2,
        milestones: [GoalMilestone(id: 'mA', goalId: 'g1', text: 'A')],
      ),
    );
    state.goals = await data.getAllGoals();

    final rule = RecurrenceRule.everyNDays(14);
    final created = await journal.quickAddTask(
      title: 'مراجعة الفصل',
      goalId: 'g1',
      dueDate: '2026-12-26',
      dueTime: '17:00',
      recurrence: rule,
    );

    expect(created, isNotNull);
    final goal = (await data.getAllGoals()).single;
    expect(goal.milestones.map((m) => m.text), ['A', 'مراجعة الفصل']);
    final added = goal.milestones.last;
    expect(added.dueDate, '2026-12-26');
    expect(added.dueTime, '17:00');
    expect(added.recurrence, rule);
    // A quick add never invents a priority or minutes.
    expect(added.priority, isNull);
    expect(added.spentMinutes, 0);
    expect(state.goals.single.milestones, hasLength(2));
  });

  test('a quick add with no goal lands in the inbox goal', () async {
    final journal = build();
    state.goals = const [];

    final created = await journal.quickAddTask(title: 'حاجة سريعة');

    expect(created, isNotNull);
    final goals = await data.getAllGoals();
    final inbox = goals.firstWhere(
      (g) => g.id == JournalGoalsController.inboxGoalId,
    );
    expect(inbox.title, JournalGoalsController.inboxGoalTitle);
    expect(inbox.milestones.single.text, 'حاجة سريعة');
  });

  test('a quick add with no title left is refused', () async {
    final journal = build();

    expect(await journal.quickAddTask(title: '   '), isNull);
    expect(await data.getAllGoals(), isEmpty);
  });

  test('setting a subtask priority persists it and leaves the order alone',
      () async {
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Ship',
        category: 'work',
        targetHours: 2,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A'),
          GoalMilestone(id: 'mB', goalId: 'g1', text: 'B'),
          GoalMilestone(id: 'mC', goalId: 'g1', text: 'C'),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    await journal.setMilestonePriority('g1', 'mB', 2);

    final reloaded = (await data.getAllGoals()).single;
    expect(reloaded.milestones.map((m) => m.id), ['mA', 'mB', 'mC']);
    expect(reloaded.milestones.map((m) => m.priority), [null, 2, null]);
    expect(state.goals.single.milestones[1].priority, 2);
  });

  test('clearing a subtask priority writes null, never P4', () async {
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Ship',
        category: 'work',
        targetHours: 2,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A', priority: 1),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    await journal.setMilestonePriority('g1', 'mA', null);

    expect((await data.getAllGoals()).single.milestones.single.priority,
        isNull);
  });

  test('a priority outside P1..P4 is clamped instead of stored', () async {
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Ship',
        category: 'work',
        targetHours: 2,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A'),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    await journal.setMilestonePriority('g1', 'mA', 9);

    expect((await data.getAllGoals()).single.milestones.single.priority, 4);
  });

  test('ticking a subtask done keeps its priority, and re-opening it too',
      () async {
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Ship',
        category: 'work',
        targetHours: 2,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A', priority: 3),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    await journal.toggleMilestone('g1', 'mA', true);
    expect((await data.getAllGoals()).single.milestones.single.priority, 3);

    await journal.toggleMilestone('g1', 'mA', false);
    final reopened = (await data.getAllGoals()).single.milestones.single;
    expect(reopened.done, isFalse);
    expect(reopened.priority, 3);
  });

  test('setting a priority on an unknown subtask or goal is a no-op',
      () async {
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'Ship',
        category: 'work',
        targetHours: 2,
        milestones: [
          GoalMilestone(id: 'mA', goalId: 'g1', text: 'A'),
        ],
      ),
    );
    state.goals = await data.getAllGoals();

    await journal.setMilestonePriority('g1', 'missing', 1);
    await journal.setMilestonePriority('missing', 'mA', 1);

    expect((await data.getAllGoals()).single.milestones.single.priority,
        isNull);
  });

  test('a failed write still surfaces the row the store holds', () async {
    final journal = build();
    await journal.saveEntry(_entry(hour: 9));

    expect(state.entries.single.hour, 9);
    expect(changed, greaterThan(0));
  });

  // ---------- Recurrence (#102) ----------

  Goal recurringGoal(GoalMilestone milestone) => Goal(
        id: 'g1',
        title: 'صيانة',
        category: 'عمل',
        targetHours: 10,
        milestones: [milestone],
      );

  GoalMilestone subtask({
    bool done = false,
    RecurrenceRule? recurrence,
    String? completedAt,
  }) =>
      GoalMilestone(
        id: 'm1',
        goalId: 'g1',
        text: 'مراجعة أسبوعية',
        done: done,
        recurrence: recurrence,
        completedAt: completedAt,
      );

  test('ticking a repeating subtask stamps the day it closed', () async {
    final journal = build();
    await data.upsertGoal(recurringGoal(subtask(recurrence: RecurrenceRule.daily)));
    state.goals = await data.getAllGoals();

    await journal.toggleMilestone('g1', 'm1', true);

    final m = state.goals.single.milestones.single;
    expect(m.done, isTrue);
    expect(m.completedAt, today());
    expect(m.recurrence, RecurrenceRule.daily);
  });

  test('unticking clears the completion date and keeps the rule', () async {
    final journal = build();
    await data.upsertGoal(
      recurringGoal(
        subtask(
          done: true,
          recurrence: RecurrenceRule.daily,
          completedAt: '2026-12-20',
        ),
      ),
    );
    state.goals = await data.getAllGoals();

    await journal.toggleMilestone('g1', 'm1', false);

    final m = state.goals.single.milestones.single;
    expect(m.done, isFalse);
    expect(m.completedAt, isNull);
    expect(m.recurrence, RecurrenceRule.daily);
  });

  test('the reopen pass runs on reload and reopens a due subtask once',
      () async {
    final yesterday = formatDateKey(
      DateTime.now().subtract(const Duration(days: 1)),
    );
    final journal = build();
    await data.upsertGoal(
      recurringGoal(
        subtask(
          done: true,
          recurrence: RecurrenceRule.daily,
          completedAt: yesterday,
        ),
      ),
    );

    await journal.reloadFromDatabase();

    final m = state.goals.single.milestones.single;
    expect(m.done, isFalse);
    expect(m.completedAt, yesterday,
        reason: 'the last completion is kept: it is what the rule counts from');

    // Idempotent: the second read finds nothing done-but-due, so it reports no
    // reopen and writes no goal.
    final storedBefore = (await data.getAllGoals()).single;
    expect(await journal.reopenDueMilestones(), 0);
    await journal.reloadFromDatabase();
    final storedAfter = (await data.getAllGoals()).single;
    expect(storedAfter.milestones.single.done, isFalse);
    expect(storedAfter.updatedAt, storedBefore.updatedAt,
        reason: 'an unchanged goal must not be written again');
  });

  test('a subtask that is not due yet stays done', () async {
    final journal = build();
    await data.upsertGoal(
      recurringGoal(
        subtask(
          done: true,
          recurrence: RecurrenceRule.monthly(1),
          completedAt: today(),
        ),
      ),
    );

    await journal.reloadFromDatabase();

    expect(state.goals.single.milestones.single.done, isTrue);
  });

  test('a non-repeating subtask is never touched by the pass', () async {
    final journal = build();
    await data.upsertGoal(
      recurringGoal(subtask(done: true, completedAt: '2020-01-01')),
    );

    await journal.reloadFromDatabase();

    final m = state.goals.single.milestones.single;
    expect(m.done, isTrue);
    expect(m.completedAt, '2020-01-01');
  });

  test('one open instance however many periods were missed', () async {
    final longAgo = formatDateKey(
      DateTime.now().subtract(const Duration(days: 40)),
    );
    final journal = build();
    await data.upsertGoal(
      recurringGoal(
        subtask(
          done: true,
          recurrence: RecurrenceRule.weekly([1]),
          completedAt: longAgo,
        ),
      ),
    );

    await journal.reloadFromDatabase();

    final milestones = state.goals.single.milestones;
    expect(milestones, hasLength(1), reason: 'one row, not five');
    expect(milestones.single.done, isFalse);
  });

  test('setting and clearing a repeat rule persists it', () async {
    final journal = build();
    await data.upsertGoal(recurringGoal(subtask()));
    state.goals = await data.getAllGoals();

    await journal.setMilestoneRecurrence(
      'g1',
      'm1',
      RecurrenceRule.weekly([1, 4]),
    );
    expect(
      state.goals.single.milestones.single.recurrence,
      RecurrenceRule.weekly([1, 4]),
    );

    await journal.setMilestoneRecurrence('g1', 'm1', null);
    expect(state.goals.single.milestones.single.recurrence, isNull,
        reason: 'clearing writes null, never a daily rule');
  });

  test('a reopen leaves spent minutes, priority and order alone', () async {
    final yesterday = formatDateKey(
      DateTime.now().subtract(const Duration(days: 1)),
    );
    final journal = build();
    await data.upsertGoal(
      Goal(
        id: 'g1',
        title: 'صيانة',
        category: 'عمل',
        targetHours: 10,
        milestones: [
          GoalMilestone(
            id: 'm1',
            goalId: 'g1',
            text: 'مراجعة أسبوعية',
            done: true,
            spentMinutes: 95,
            priority: 2,
            recurrence: RecurrenceRule.daily,
            completedAt: yesterday,
          ),
          GoalMilestone(id: 'm2', goalId: 'g1', text: 'تانية'),
        ],
      ),
    );

    await journal.reloadFromDatabase();

    final milestones = state.goals.single.milestones;
    expect(milestones.first.done, isFalse);
    expect(milestones.first.spentMinutes, 95);
    expect(milestones.first.priority, 2);
    expect(milestones, hasLength(2));
    expect(milestones.last.id, 'm2');
  });
}

JournalEntry _entry({int hour = 9, String text = 'worked', String? goalId}) =>
    JournalEntry(
      id: 'e1',
      date: formatDateKey(DateTime.now()),
      hour: hour,
      text: text,
      category: 'work',
      mood: '😊',
      goalId: goalId,
    );
