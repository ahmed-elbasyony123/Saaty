import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/reminder_scheduler.dart';
import 'package:saaty_journal/services/reminder_toast_plan.dart';

/// The toast plan is everything about a reminder that does not need Windows:
/// scenario, sound routing, ring count, inline reply and payload.
void main() {
  ReminderFire fire(
    ReminderKind kind, {
    int hour = 9,
    int intervalHours = 1,
    int streakDays = 0,
  }) =>
      ReminderFire(
        kind: kind,
        slotStart: DateTime(2026, 12, 25, hour),
        slotKey: '${kind.id}:2026-12-25T$hour',
        hour: hour,
        intervalHours: intervalHours,
        streakDays: streakDays,
      );

  test('alarm mode is a persistent toast with a double ring', () {
    final plan = buildReminderToastPlan(
      fire: fire(ReminderKind.hourlyCheckin),
      settings: AppSettings(reminderMode: ReminderMode.alarm),
      title: 't',
      body: 'b',
    );

    expect(plan.scenario, ReminderToastScenario.alarm);
    expect(plan.persistent, isTrue);
    expect(plan.highPriority, isTrue);
    expect(plan.ringCount, 2);
  });

  test('notification mode is a standard toast with a single chime', () {
    final plan = buildReminderToastPlan(
      fire: fire(ReminderKind.hourlyCheckin),
      settings: AppSettings(reminderMode: ReminderMode.notification),
      title: 't',
      body: 'b',
    );

    expect(plan.scenario, ReminderToastScenario.standard);
    expect(plan.persistent, isFalse);
    expect(plan.ringCount, 1);
  });

  test('a custom sound silences the toast and plays the WAV from Dart', () {
    final plan = buildReminderToastPlan(
      fire: fire(ReminderKind.hourlyCheckin),
      settings: AppSettings(notificationSoundKey: 'saaty_chime'),
      title: 't',
      body: 'b',
    );

    expect(plan.soundKey, 'saaty_chime');
    expect(plan.silent, isTrue);
    expect(plan.soundAsset, 'sounds/saaty_chime.wav');
  });

  test('the default sound leaves the audio to Windows', () {
    final plan = buildReminderToastPlan(
      fire: fire(ReminderKind.hourlyCheckin),
      settings: AppSettings(notificationSoundKey: 'default'),
      title: 't',
      body: 'b',
    );

    expect(plan.silent, isFalse);
    expect(plan.soundAsset, isNull);
  });

  test('an unknown sound key falls back to the bell', () {
    final plan = buildReminderToastPlan(
      fire: fire(ReminderKind.hourlyCheckin),
      settings: AppSettings(notificationSoundKey: 'nope'),
      title: 't',
      body: 'b',
    );

    expect(plan.soundKey, 'saaty_bell');
    expect(plan.soundAsset, 'sounds/saaty_bell.wav');
  });

  test('the hourly toast carries an inline reply for its own hour', () {
    final plan = buildReminderToastPlan(
      fire: fire(ReminderKind.hourlyCheckin, hour: 14, intervalHours: 2),
      settings: AppSettings(),
      title: 't',
      body: 'b',
    );

    expect(plan.hasQuickReply, isTrue);
    expect(plan.quickReplyHour, 14);
    expect(plan.payload, 'hourly_checkin:2026-12-25:14');
    expect(plan.quickReplyInputId, kQuickReplyActionId);
  });

  test('the recap toast has no quick reply', () {
    final plan = buildReminderToastPlan(
      fire: fire(ReminderKind.eveningRecap, hour: 21),
      settings: AppSettings(),
      title: 't',
      body: 'b',
    );

    expect(plan.hasQuickReply, isFalse);
    expect(plan.payload, kDailyRecapPayload);
  });

  test('the streak warning replies against its own hour', () {
    final plan = buildReminderToastPlan(
      fire: fire(ReminderKind.streakRisk, hour: 21, streakDays: 7),
      settings: AppSettings(),
      title: 't',
      body: 'b',
    );

    expect(plan.payload, kStreakRiskPayload);
    expect(plan.quickReplyHour, 21);
  });

  test('each kind owns a stable toast id so it replaces itself', () {
    final ids = {
      for (final kind in ReminderKind.values)
        kind: buildReminderToastPlan(
          fire: fire(kind, hour: 21),
          settings: AppSettings(),
          title: 't',
          body: 'b',
        ).id,
    };

    expect(ids.values.toSet().length, ReminderKind.values.length);
  });

  test('the payload parser only accepts a check-in hour', () {
    expect(tryParseCheckinHour('hourly_checkin:7'), 7);
    expect(tryParseCheckinHour('hourly_checkin:24'), isNull);
    expect(tryParseCheckinHour('daily_recap'), isNull);
    expect(tryParseCheckinHour(null), isNull);
  });

  test('a one-off reminder carries the day it belongs to', () {
    final target = parseCheckinTarget(
      'hourly_checkin:2026-12-24:23',
      now: DateTime(2026, 12, 25, 0, 10),
    );

    expect(target, (dateKey: '2026-12-24', hour: 23));
  });

  test('a weekly reminder resolves to the day it names, not the tap day', () {
    // 2026-12-23 is a Wednesday. The reminder fires at 23:00 that day and is
    // tapped at 00:10 on Thursday the 24th.
    final target = parseCheckinTarget(
      weeklyHourlyCheckinPayload(23, 3),
      now: DateTime(2026, 12, 24, 0, 10),
    );

    expect(target, (dateKey: '2026-12-23', hour: 23));
  });

  test('an hour-only payload from an older build names yesterday after '
      'midnight', () {
    final target = parseCheckinTarget(
      'hourly_checkin:23',
      now: DateTime(2026, 12, 25, 0, 10),
    );

    expect(target, (dateKey: '2026-12-24', hour: 23));
  });

  test('a notification with no payload falls back to the hour that just '
      'ended', () {
    expect(
      previousHourCheckinTarget(now: DateTime(2026, 12, 25, 0, 10)),
      (dateKey: '2026-12-24', hour: 23),
    );
    expect(
      previousHourCheckinTarget(now: DateTime(2026, 12, 25, 9, 5)),
      (dateKey: '2026-12-25', hour: 8),
    );
  });

  test('the hourly plan carries the slot date, not the day it was built', () {
    final plan = buildReminderToastPlan(
      fire: ReminderFire(
        kind: ReminderKind.hourlyCheckin,
        slotStart: DateTime(2026, 12, 24, 23),
        slotKey: 'hourly:2026-12-24T23',
        hour: 23,
      ),
      settings: AppSettings(),
      title: 't',
      body: 'b',
    );

    expect(plan.payload, 'hourly_checkin:2026-12-24:23');
    expect(
      parseCheckinTarget(plan.payload, now: DateTime(2026, 12, 25, 0, 10)),
      (dateKey: '2026-12-24', hour: 23),
    );
  });

  test('a one-off toast reuses the same plan shape', () {
    final plan = ReminderToastPlan.adHoc(
      id: 999,
      title: 't',
      body: 'b',
      soundKey: 'saaty_soft',
      highPriority: true,
    );

    expect(plan.silent, isTrue);
    expect(plan.soundAsset, 'sounds/saaty_soft.wav');
    expect(plan.scenario, ReminderToastScenario.alarm);
    expect(plan.hasQuickReply, isFalse);
  });
}
