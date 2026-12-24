import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/calendar_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';

/// Seam B: the calendar coordinator's own public API.
///
/// The Google Calendar client is still a singleton (it talks to a platform
/// auth adapter), so these tests cover what the coordinator does with the
/// events it gets back rather than the fetch itself.
void main() {
  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late RecordingReminderGateway reminders;
  late AppSessionState state;
  late List<String> snacks;

  setUp(() {
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    reminders = RecordingReminderGateway();
    state = AppSessionState();
    snacks = [];
  });

  CalendarController build() {
    final hooks = SessionHooks(
      onChanged: () {},
      refreshWidgets: () async {},
      showSnack: snacks.add,
      showSnackBar: (_) {},
      scheduleCloudSync: () {},
      syncStreakRiskReminder: () async {},
      navigatorContext: () => null,
      updateSettings: (updated) async {},
      rescheduleReminders: () async {},
    );
    return CalendarController(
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

  test('a sync replaces today cache with what the calendar returned', () async {
    final today = formatDateKey(DateTime.now());
    await data.replaceCalendarEventsForDate(today, [
      CalendarEventItem(
        id: 'stale',
        title: 'Old meeting',
        date: today,
        startHour: 9,
        endHour: 10,
      ),
    ]);
    state.todayCalendarEvents = await data.getCalendarEventsForDate(today);
    final calendar = build();

    await calendar.syncCalendarNow();

    expect(state.todayCalendarEvents, isEmpty);
    expect(await data.getCalendarEventsForDate(today), isEmpty);
    expect(snacks.single, contains('0'));
  });

  test('a sync reschedules reminders with the new busy hours', () async {
    final calendar = build();

    await calendar.syncCalendarNow();

    expect(reminders.scheduleCount, 1);
  });
}
