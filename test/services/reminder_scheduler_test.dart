import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/quiet_window_service.dart';
import 'package:saaty_journal/services/reminder_scheduler.dart';

/// The scheduler is the piece that fails quietly if it is wrong: it decides
/// whether a reminder is due, and a mistake shows up as a reminder that never
/// arrives or one that arrives four times.
void main() {
  const day = '2026-12-25';

  ReminderInputs inputs({
    AppSettings? settings,
    Set<int> busyHours = const {},
    List<QuietWindow> quietWindows = const [],
    DateTime? muteUntil,
    Map<ReminderKind, String> keys = const {},
    int streak = 0,
    bool hasActivity = false,
  }) =>
      ReminderInputs(
        settings: settings ?? AppSettings(),
        busyHours: busyHours,
        quietWindows: quietWindows,
        muteUntil: muteUntil,
        lastFiredSlotKeys: keys,
        readStreakRisk: () => StreakRiskSnapshot(
          currentStreak: streak,
          hasActivityToday: hasActivity,
        ),
      );

  final scheduler = ReminderScheduler();

  test('fires the slot that contains the wall-clock hour', () {
    final decision = scheduler.evaluate(
      inputs(),
      at: DateTime(2026, 12, 25, 9, 20),
    );

    final fire = decision.fire!;
    expect(fire.kind, ReminderKind.hourlyCheckin);
    expect(fire.hour, 9);
    expect(fire.slotStart, DateTime(2026, 12, 25, 9));
    expect(fire.slotKey, 'hourly:$day' 'T09');
    expect(fire.intervalHours, 1);
  });

  test('follows the configured step instead of the hour', () {
    final decision = scheduler.evaluate(
      inputs(settings: AppSettings(checkinIntervalHours: 2)),
      at: DateTime(2026, 12, 25, 11, 5),
    );

    expect(decision.fire!.hour, 10);
    expect(decision.fire!.intervalHours, 2);
  });

  test('nothing is due before the day window opens', () {
    final decision = scheduler.evaluate(
      inputs(settings: AppSettings(startHour: 8)),
      at: DateTime(2026, 12, 25, 7, 30),
    );

    expect(decision.fire, isNull);
    expect(decision.lastFiredSlotKeys, isEmpty);
  });

  test('a slot just past the window still fires inside the grace', () {
    final decision = scheduler.evaluate(
      inputs(settings: AppSettings(endHour: 23)),
      at: DateTime(2026, 12, 25, 23, 30),
    );

    expect(decision.fire!.hour, 23);
  });

  test('a slot older than the grace is dropped, not shown late', () {
    final decision = scheduler.evaluate(
      inputs(settings: AppSettings(endHour: 20)),
      at: DateTime(2026, 12, 25, 23, 0),
    );

    expect(decision.fire, isNull);
    // Consumed, so the 20:00 slot can never arrive later in the night.
    expect(decision.lastFiredSlotKeys[ReminderKind.hourlyCheckin], 'hourly:$day' 'T20');
  });

  test('a wide slot still fires on wake while its window is open', () {
    final decision = scheduler.evaluate(
      inputs(settings: AppSettings(checkinIntervalHours: 3)),
      at: DateTime(2026, 12, 25, 9, 30),
    );

    // The 08:00 slot runs until 11:00, so waking at 09:30 still gets it.
    expect(decision.fire!.hour, 8);
    expect(decision.fire!.intervalHours, 3);
  });

  test('a wide slot that is past its window is dropped', () {
    final decision = scheduler.evaluate(
      inputs(settings: AppSettings(checkinIntervalHours: 3, endHour: 20)),
      at: DateTime(2026, 12, 25, 23, 5),
    );

    expect(decision.fire, isNull);
    expect(decision.lastFiredSlotKeys[ReminderKind.hourlyCheckin], 'hourly:$day' 'T20');
  });

  test('the same slot never fires twice', () {
    final first = scheduler.evaluate(inputs(), at: DateTime(2026, 12, 25, 9, 0));
    expect(first.fire, isNotNull);

    final second = scheduler.evaluate(
      inputs(keys: first.lastFiredSlotKeys),
      at: DateTime(2026, 12, 25, 9, 59),
    );

    expect(second.fire, isNull);
  });

  test('waking from sleep fires the most recent missed slot only', () {
    final decision = scheduler.evaluate(
      inputs(keys: {ReminderKind.hourlyCheckin: 'hourly:$day' 'T08'}),
      at: DateTime(2026, 12, 25, 12, 20),
    );

    expect(decision.fire!.hour, 12);
    expect(decision.lastFiredSlotKeys[ReminderKind.hourlyCheckin], 'hourly:$day' 'T12');
  });

  test('a quiet window suppresses the slot and burns its key', () {
    final decision = scheduler.evaluate(
      inputs(
        quietWindows: [
          QuietWindow(id: 'lunch', name: 'غداء', startMinute: 12 * 60, endMinute: 13 * 60),
        ],
      ),
      at: DateTime(2026, 12, 25, 12, 5),
    );

    expect(decision.fire, isNull);
    expect(decision.lastFiredSlotKeys[ReminderKind.hourlyCheckin], 'hourly:$day' 'T12');
  });

  test('mute-until suppresses without replaying the slot afterwards', () {
    final muted = scheduler.evaluate(
      inputs(muteUntil: DateTime(2026, 12, 25, 12, 45)),
      at: DateTime(2026, 12, 25, 12, 5),
    );
    expect(muted.fire, isNull);

    final afterMute = scheduler.evaluate(
      inputs(keys: muted.lastFiredSlotKeys),
      at: DateTime(2026, 12, 25, 12, 50),
    );
    expect(afterMute.fire, isNull);
  });

  test('calendar busy hours only suppress while smart DND is on', () {
    final suppressed = scheduler.evaluate(
      inputs(busyHours: {12}),
      at: DateTime(2026, 12, 25, 12, 10),
    );
    expect(suppressed.fire, isNull);

    final allowed = scheduler.evaluate(
      inputs(busyHours: {12}, settings: AppSettings(smartDndEnabled: false)),
      at: DateTime(2026, 12, 25, 12, 10),
    );
    expect(allowed.fire, isNotNull);
  });

  test('the journal module owns the hourly reminder', () {
    expect(
      scheduler
          .evaluate(inputs(settings: AppSettings(hourlyEnabled: false)),
              at: DateTime(2026, 12, 25, 9, 10))
          .fire,
      isNull,
    );
    expect(
      scheduler
          .evaluate(inputs(settings: AppSettings(journalEnabled: false)),
              at: DateTime(2026, 12, 25, 9, 10))
          .fire,
      isNull,
    );
  });

  test('the evening recap fires at its own hour', () {
    final decision = scheduler.evaluate(
      inputs(
        settings: AppSettings(hourlyEnabled: false, recapEnabled: true, recapHour: 20),
      ),
      at: DateTime(2026, 12, 25, 20, 10),
    );

    expect(decision.fire!.kind, ReminderKind.eveningRecap);
    expect(decision.fire!.slotKey, 'recap:$day' 'T20');
  });

  test('the 9 PM streak warning carries the live streak length', () {
    final decision = scheduler.evaluate(
      inputs(streak: 12),
      at: DateTime(2026, 12, 25, 21, 5),
    );

    final fire = decision.fire!;
    expect(fire.kind, ReminderKind.streakRisk);
    expect(fire.streakDays, 12);
    expect(fire.slotKey, 'streak:$day' 'T21');
  });

  test('the 9 PM warning stays quiet once today has activity', () {
    final decision = scheduler.evaluate(
      inputs(streak: 12, hasActivity: true),
      at: DateTime(2026, 12, 25, 21, 5),
    );

    expect(decision.fire?.kind, isNot(ReminderKind.streakRisk));
  });

  test('the 9 PM warning is evaluated live, not from a launch snapshot', () {
    var hasActivity = false;
    final live = ReminderInputs(
      settings: AppSettings(),
      readStreakRisk: () => StreakRiskSnapshot(
        currentStreak: 12,
        hasActivityToday: hasActivity,
      ),
    );

    final beforeNine = scheduler.evaluate(live, at: DateTime(2026, 12, 25, 20, 59));
    expect(beforeNine.fire?.kind, isNot(ReminderKind.streakRisk));

    // The user logs at 21:03; the tick at 21:05 must not warn.
    hasActivity = true;
    final afterLogging =
        scheduler.evaluate(live, at: DateTime(2026, 12, 25, 21, 5));
    expect(afterLogging.fire?.kind, isNot(ReminderKind.streakRisk));

    // Next evening, still at risk: the warning does fire.
    final nextEvening = scheduler.evaluate(
      ReminderInputs(
        settings: AppSettings(),
        lastFiredSlotKeys: afterLogging.lastFiredSlotKeys,
        readStreakRisk: () =>
            const StreakRiskSnapshot(currentStreak: 12, hasActivityToday: false),
      ),
      at: DateTime(2026, 12, 26, 21, 5),
    );
    expect(nextEvening.fire!.kind, ReminderKind.streakRisk);
  });

  test('one reminder per instant: streak risk outranks recap and hourly', () {
    final decision = scheduler.evaluate(
      inputs(
        settings: AppSettings(recapEnabled: true, recapHour: 21),
        streak: 4,
      ),
      at: DateTime(2026, 12, 25, 21, 5),
    );

    expect(decision.fire!.kind, ReminderKind.streakRisk);
    // The others due at the same moment are consumed, not queued up behind it.
    expect(decision.lastFiredSlotKeys[ReminderKind.eveningRecap], 'recap:$day' 'T21');
    expect(
      decision.lastFiredSlotKeys[ReminderKind.hourlyCheckin],
      'hourly:$day' 'T21',
    );
  });

  test('every kind keeps its own key', () {
    final decision = scheduler.evaluate(
      inputs(
        settings: AppSettings(recapEnabled: true, recapHour: 20),
        streak: 3,
      ),
      at: DateTime(2026, 12, 25, 20, 5),
    );

    final recap = decision.lastFiredSlotKeys[ReminderKind.eveningRecap];
    final hourly = decision.lastFiredSlotKeys[ReminderKind.hourlyCheckin];
    expect(recap, isNotNull);
    expect(hourly, isNotNull);
    expect(recap, isNot(hourly));
  });

  test('a wall clock that moves backwards does not replay an earlier hour', () {
    final decision = scheduler.evaluate(
      inputs(keys: {ReminderKind.hourlyCheckin: 'hourly:$day' 'T14'}),
      at: DateTime(2026, 12, 25, 9, 30),
    );

    expect(decision.fire, isNull);
  });

  test('a new day is a new slot', () {
    final decision = scheduler.evaluate(
      inputs(keys: {ReminderKind.hourlyCheckin: 'hourly:2026-12-24T09'}),
      at: DateTime(2026, 12, 25, 9, 5),
    );

    expect(decision.fire!.slotKey, 'hourly:$day' 'T09');
  });

  test('the catch-up grace can be tightened for a cold start', () {
    final decision = scheduler.evaluate(
      inputs(),
      at: DateTime(2026, 12, 25, 9, 20),
      grace: const Duration(minutes: 5),
    );

    expect(decision.fire, isNull);
    expect(decision.lastFiredSlotKeys[ReminderKind.hourlyCheckin], 'hourly:$day' 'T09');
  });
}
