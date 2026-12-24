import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/notification_transport.dart';
import 'package:saaty_journal/services/reminder_dedupe_store.dart';
import 'package:saaty_journal/services/reminder_runner.dart';
import 'package:saaty_journal/services/reminder_scheduler.dart';
import 'package:saaty_journal/services/reminder_toast_plan.dart';

class _RecordingTransport extends NoopNotificationTransport {
  final List<ReminderToastPlan> shown = [];
  bool throwOnShow = false;

  @override
  bool get requiresInProcessScheduler => true;

  @override
  Future<void> showReminder(ReminderToastPlan plan) async {
    if (throwOnShow) throw StateError('toast failed');
    shown.add(plan);
  }
}

void main() {
  late _RecordingTransport transport;
  late InMemoryReminderDedupeStore store;
  late DateTime now;

  ReminderRunner build() => ReminderRunner(
        scheduler: ReminderScheduler(clock: () => now),
        store: store,
        transport: transport,
        readInputs: () async => ReminderInputs(
          settings: AppSettings(),
          lastFiredSlotKeys: await store.load(),
          readStreakRisk: () => const StreakRiskSnapshot(
            currentStreak: 0,
            hasActivityToday: false,
          ),
        ),
        buildPlan: (fire) => buildReminderToastPlan(
          fire: fire,
          settings: AppSettings(),
          title: 'title ${fire.slotKey}',
          body: 'body',
        ),
        timerFactory: (interval, callback) => throw UnimplementedError(
          'the tick is driven by hand in tests',
        ),
        startupGrace: const Duration(minutes: 5),
      );

  setUp(() {
    transport = _RecordingTransport();
    store = InMemoryReminderDedupeStore();
    now = DateTime(2026, 12, 25, 9, 2);
  });

  test('a tick shows the due reminder and remembers the slot', () async {
    final runner = build();

    final fire = await runner.tick();

    expect(fire?.hour, 9);
    expect(transport.shown, hasLength(1));
    // The payload now names the day the slot belongs to, so a reminder tapped
    // after midnight still files under its own day.
    expect(transport.shown.single.payload, 'hourly_checkin:2026-12-25:9');
    expect(store.keys[ReminderKind.hourlyCheckin], 'hourly:2026-12-25T09');
    expect(store.saveCount, 1);
  });

  test('a second tick in the same slot shows nothing and saves nothing', () async {
    final runner = build();
    await runner.tick();

    final second = await runner.tick();

    expect(second, isNull);
    expect(transport.shown, hasLength(1));
    expect(store.saveCount, 1);
  });

  test('a cold start consumes the missed slot instead of toasting it', () async {
    now = DateTime(2026, 12, 25, 9, 20);
    final runner = build();

    final fire = await runner.tick();

    // 09:20 with a five minute startup grace: the 09:00 slot is dropped.
    expect(fire, isNull);
    expect(transport.shown, isEmpty);
    expect(store.keys[ReminderKind.hourlyCheckin], 'hourly:2026-12-25T09');
  });

  test('a failing transport does not break the loop', () async {
    transport.throwOnShow = true;
    final runner = build();

    final fire = await runner.tick();

    expect(fire, isNull);
    expect(store.keys[ReminderKind.hourlyCheckin], 'hourly:2026-12-25T09');
  });
}
