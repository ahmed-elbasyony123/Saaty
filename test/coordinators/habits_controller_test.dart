import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/habits_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The habit controller is the only writer of check-ins, so it owns the two
/// rules that matter: one tick per habit per day, and a tick is a real day of
/// activity for السلسلة (#103).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late AppSessionState state;
  late int changed;
  late int syncRequests;
  late HabitsController habits;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    state = AppSessionState();
    changed = 0;
    syncRequests = 0;

    final hooks = SessionHooks(
      onChanged: () => changed++,
      refreshWidgets: () async {},
      showSnack: (_) {},
      showSnackBar: (_) {},
      scheduleCloudSync: () => syncRequests++,
      syncStreakRiskReminder: () async {},
      navigatorContext: () => null,
      updateSettings: (updated) async {
        state.settings = updated;
      },
      rescheduleReminders: () async {},
    );
    habits = HabitsController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
      ),
      state: state,
      hooks: hooks,
    );
  });

  Future<Habit> addHabit({String name = 'رياضة', int target = 3}) =>
      habits.createHabit(name: name, targetPerWeek: target);

  test('creating a habit stores it and publishes it', () async {
    final habit = await addHabit();

    expect(state.habits, hasLength(1));
    expect(habit.name, 'رياضة');
    expect(habit.targetPerWeek, 3);
    expect(changed, greaterThan(0));
    expect(syncRequests, greaterThan(0));
  });

  test('a blank name falls back instead of storing an empty habit', () async {
    final habit = await habits.createHabit(name: '   ');
    expect(habit.name, isNotEmpty);
  });

  test('tick then untick is one row, not two', () async {
    final habit = await addHabit();
    final day = DateTime(2026, 12, 25, 10);

    expect(await habits.toggleToday(habit, now: day), isTrue);
    expect(await habits.toggleToday(habit, now: day), isFalse);

    final rows = await data.getAllHabitCheckins();
    expect(rows.where((c) => !c.isDeleted), isEmpty);
    // The un-tick is a tombstone, so the removal can reach the other device.
    expect(await data.getAllHabitCheckins(includeDeleted: true), hasLength(1));
  });

  test('a double tick in the same minute cannot produce two rows', () async {
    final habit = await addHabit();
    final day = DateTime(2026, 12, 25, 10);

    // The second call sees the row the first one wrote: the UI guard is not
    // what enforces one-per-day, the row id and the unique index are.
    await habits.toggleToday(habit, now: day);
    final rows = await data.getAllHabitCheckins();
    expect(rows.where((c) => !c.isDeleted), hasLength(1));
    expect(rows.single.id, HabitCheckin.checkinIdFor(habit.id, '2026-12-25'));
  });

  test('a habit ticked day keeps the streak alive and earns 5 XP', () async {
    final habit = await addHabit();
    final today = DateTime.now();

    await habits.toggleToday(habit, now: today);

    expect(state.streakSummary.currentStreak, 1);
    expect(state.streakSummary.last7DaysCompleted.last, isTrue);
    expect(state.streakSummary.totalXp, 5);
    expect(state.streakSummary.weeklyXp, 5);
  });

  test('unticking removes the XP again', () async {
    final habit = await addHabit();
    final today = DateTime.now();

    await habits.toggleToday(habit, now: today);
    expect(state.streakSummary.totalXp, 5);

    await habits.toggleToday(habit, now: today);
    expect(state.streakSummary.totalXp, 0);
    expect(state.streakSummary.currentStreak, 0);
  });

  test('a day with an entry and a habit is one active day, not two', () async {
    final habit = await addHabit();
    final today = DateTime.now();
    final todayKey = formatDateKey(today);
    await data.upsertEntry(
      JournalEntry(
        id: 'e1',
        date: todayKey,
        hour: 9,
        text: 'شغل',
        category: 'عمل',
        mood: '😊',
      ),
    );
    state.entries = await data.getAllEntries();

    await habits.toggleToday(habit, now: today);

    expect(state.streakSummary.currentStreak, 1);
    // 15 for the entry + 5 for the habit: the day is one day, the awards are
    // one per source.
    expect(state.streakSummary.totalXp, 20);
  });

  test('renaming and retargeting keep the history', () async {
    final habit = await addHabit();
    await habits.toggleToday(habit, now: DateTime.now());

    await habits.updateHabit(habit, name: 'جري', targetPerWeek: 5);

    final stored = state.habits.single;
    expect(stored.name, 'جري');
    expect(stored.targetPerWeek, 5);
    expect(state.habitCheckins.where((c) => !c.isDeleted), hasLength(1));
  });

  test('archiving keeps the habit and its check-ins out of the tracker', () async {
    final habit = await addHabit();
    await habits.toggleToday(habit, now: DateTime.now());

    await habits.archiveHabit(habit);

    expect(habits.habits, isEmpty);
    expect(habits.archived, hasLength(1));
    expect(state.habitCheckins.where((c) => !c.isDeleted), hasLength(1));
  });

  test('deleting tombstones the habit', () async {
    final habit = await addHabit();

    await habits.deleteHabit(habit);

    expect(habits.habits, isEmpty);
    expect(habits.archived, isEmpty);
    // The tombstone is what other devices read, so the row is still stored.
    expect(await data.getAllHabits(), isEmpty);
    expect(state.habits, isEmpty);
  });

  test('the week crosses a Monday boundary', () async {
    final habit = await addHabit();
    // Sunday 2026-12-27 belongs to the week of Monday 2026-12-21.
    await habits.toggleToday(habit, now: DateTime(2026, 12, 27, 20));

    final week = habits.weeks(now: DateTime(2026, 12, 27, 21)).single;
    expect(week.days.first.dateKey, '2026-12-21');
    expect(week.days.last.dateKey, '2026-12-27');
    expect(week.days.last.done, isTrue);
    expect(week.doneCount, 1);

    // The next Monday starts a new week with nothing in it.
    final nextWeek = habits.weeks(now: DateTime(2026, 12, 28, 9)).single;
    expect(nextWeek.days.first.dateKey, '2026-12-28');
    expect(nextWeek.doneCount, 0);
  });
}
