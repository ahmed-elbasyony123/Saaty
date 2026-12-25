import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/goal_deadline.dart';
import 'package:saaty_journal/services/reminder_dedupe_store.dart';
import 'package:saaty_journal/services/reminder_scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The dedupe store is what stops a reminder from arriving twice, so it has to
/// keep both halves of the state: the per-kind map it always had, and the new
/// per-goal set (#99).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('both halves round-trip through the prefs store', () async {
    const store = SharedPrefsReminderDedupeStore();

    await store.save({ReminderKind.hourlyCheckin: 'hourly:2026-12-25T09'});
    await store.saveGoalDeadlineKeys({'g1:2026-12-25', 'g2:2026-12-26'});

    final reloaded = const SharedPrefsReminderDedupeStore();
    expect(
      await reloaded.load(),
      {ReminderKind.hourlyCheckin: 'hourly:2026-12-25T09'},
    );
    expect(
      await reloaded.loadGoalDeadlineKeys(),
      {'g1:2026-12-25', 'g2:2026-12-26'},
    );
  });

  test('a value written by an older build still loads', () async {
    // The shape before this ticket: one string per kind, no goal keys.
    SharedPreferences.setMockInitialValues({
      SharedPrefsReminderDedupeStore.prefsKey:
          '{"hourly":"hourly:2026-12-25T09","streak":"streak:2026-12-24T21"}',
    });

    const store = SharedPrefsReminderDedupeStore();
    expect(await store.load(), {
      ReminderKind.hourlyCheckin: 'hourly:2026-12-25T09',
      ReminderKind.streakRisk: 'streak:2026-12-24T21',
    });
    expect(await store.loadGoalDeadlineKeys(), isEmpty);
  });

  test('saving goal keys leaves the per-kind map alone', () async {
    const store = SharedPrefsReminderDedupeStore();
    await store.save({ReminderKind.eveningRecap: 'recap:2026-12-25T21'});

    await store.saveGoalDeadlineKeys({'g1:2026-12-25'});

    expect(
      await store.load(),
      {ReminderKind.eveningRecap: 'recap:2026-12-25T21'},
    );
  });

  test('clear wipes both halves', () async {
    const store = SharedPrefsReminderDedupeStore();
    await store.save({ReminderKind.hourlyCheckin: 'hourly:2026-12-25T09'});
    await store.saveGoalDeadlineKeys({'g1:2026-12-25'});

    await store.clear();

    expect(await store.load(), isEmpty);
    expect(await store.loadGoalDeadlineKeys(), isEmpty);
  });

  test('the stored goal set is pruned to today and later, so it cannot grow '
      'forever', () async {
    const store = SharedPrefsReminderDedupeStore();
    await store.saveGoalDeadlineKeys({
      'g_old:2026-11-01',
      'g_old:2026-12-24',
      'g_today:2026-12-25',
    });

    final inputs = ReminderInputs(
      settings: AppSettings(hourlyEnabled: false, journalEnabled: false),
      readStreakRisk: () =>
          const StreakRiskSnapshot(currentStreak: 0, hasActivityToday: false),
      lastFiredGoalDeadlineKeys: await store.loadGoalDeadlineKeys(),
    );
    final decision = ReminderScheduler().evaluate(
      inputs,
      at: DateTime(2026, 12, 25, 12, 0),
    );
    await store.saveGoalDeadlineKeys(decision.lastFiredGoalDeadlineKeys);

    expect(await store.loadGoalDeadlineKeys(), {'g_today:2026-12-25'});
  });
}
