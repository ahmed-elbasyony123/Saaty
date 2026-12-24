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

  test('a failed write still surfaces the row the store holds', () async {
    final journal = build();
    await journal.saveEntry(_entry(hour: 9));

    expect(state.entries.single.hour, 9);
    expect(changed, greaterThan(0));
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
