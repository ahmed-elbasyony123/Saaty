import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/calendar_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';

/// Seam B: the calendar coordinator's own public API, with the Google
/// connection coming from [AppDependencies.calendar].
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

  CalendarController build({
    FakeCalendarGateway? calendar,
    PlatformCapabilities capabilities = const PlatformCapabilities.windows(),
    GoogleCalendarAuthAdapter? calendarAuth,
  }) {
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
        capabilities: capabilities,
        data: data,
        settings: settingsStore,
        reminders: reminders,
        calendar: calendar ?? FakeCalendarGateway(),
        calendarAuth: calendarAuth,
      ),
      state: state,
      hooks: hooks,
    );
  }

  JournalEntry entry() => JournalEntry(
        id: 'e1',
        date: formatDateKey(DateTime.now()),
        hour: 9,
        text: 'كتابة',
        category: 'عمل',
        mood: '😊',
      );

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

  test('a real push marks the entry synced with the event id Google returned',
      () async {
    final gateway = FakeCalendarGateway(
      isSignedIn: true,
      pushOutcome: CalendarPushOutcome.synced,
      pushEventId: 'evt-42',
    );
    final calendar = build(calendar: gateway);

    await calendar.syncEntryToCalendar(entry());

    final stored = (await data.getAllEntries()).single;
    expect(stored.syncedToCalendar, isTrue);
    expect(stored.calendarEventId, 'evt-42');
    expect(snacks, ['تمت الإضافة إلى Google Calendar ✓']);
  });

  test('the browser template fallback never marks the entry synced', () async {
    final gateway = FakeCalendarGateway(
      pushOutcome: CalendarPushOutcome.templateOpened,
    );
    final calendar = build(calendar: gateway);
    await data.upsertEntry(entry());

    await calendar.syncEntryToCalendar(entry());

    final stored = (await data.getAllEntries()).single;
    expect(stored.syncedToCalendar, isFalse);
    expect(stored.calendarEventId, isNull);
    expect(snacks.single, contains('المتصفح'));
    expect(snacks.single, isNot(contains('تمت الإضافة')));
  });

  test('a failed push leaves the entry alone and stays quiet', () async {
    final gateway = FakeCalendarGateway(
      pushOutcome: CalendarPushOutcome.failed,
    );
    final calendar = build(calendar: gateway);
    await data.upsertEntry(entry());

    await calendar.syncEntryToCalendar(entry());

    final stored = (await data.getAllEntries()).single;
    expect(stored.syncedToCalendar, isFalse);
    expect(snacks, isEmpty);
  });

  test('a desktop sign-in failure points at the desktop client id', () async {
    final calendar = build(
      calendar: FakeCalendarGateway(),
      calendarAuth: NoopGoogleCalendarAuthAdapter(),
    );

    await calendar.handleGoogleSignInToggle();

    expect(snacks.single, contains('GOOGLE_DESKTOP_CLIENT_ID'));
    expect(snacks.single, isNot(contains('SHA-1')));
  });

  test('an Android sign-in failure still mentions the OAuth SHA-1', () async {
    final calendar = build(
      calendar: FakeCalendarGateway(),
      capabilities: const PlatformCapabilities.android(),
    );

    await calendar.handleGoogleSignInToggle();

    expect(snacks.single, contains('SHA-1'));
  });

  test('an expired connection asks for a reconnect and keeps cached events',
      () async {
    final today = formatDateKey(DateTime.now());
    await data.replaceCalendarEventsForDate(today, [
      CalendarEventItem(
        id: 'cached',
        title: 'Cached meeting',
        date: today,
        startHour: 11,
        endHour: 12,
      ),
    ]);
    final gateway = FakeCalendarGateway(needsReconnect: true);
    final calendar = build(calendar: gateway);

    await calendar.syncCalendarNow();

    expect(await data.getCalendarEventsForDate(today), hasLength(1));
    expect(snacks.single, contains('أعد الربط'));
  });

  test('signing in syncs today and names the connected account', () async {
    final gateway = FakeCalendarGateway(
      session: const CalendarAuthSession(
        email: 'ahmed@example.com',
        authHeaders: {},
      ),
      events: [
        CalendarEventItem(
          id: 'evt-1',
          title: 'Standup',
          date: formatDateKey(DateTime.now()),
          startHour: 9,
          endHour: 10,
        ),
      ],
    );
    final calendar = build(calendar: gateway);

    await calendar.handleGoogleSignInToggle();

    expect(gateway.signInCalls, 1);
    expect(state.todayCalendarEvents, hasLength(1));
    expect(snacks.last, contains('ahmed@example.com'));
  });

  test('signing out reports the disconnect', () async {
    final gateway = FakeCalendarGateway(
      isSignedIn: true,
      session: const CalendarAuthSession(email: 'a@b.c', authHeaders: {}),
    );
    final calendar = build(calendar: gateway);

    await calendar.handleGoogleSignInToggle();

    expect(gateway.signOutCalls, 1);
    expect(snacks.single, contains('تم فصل'));
  });

  test('a stored connection is restored at startup without a browser', () async {
    final gateway = FakeCalendarGateway(
      session: const CalendarAuthSession(
        email: 'ahmed@example.com',
        authHeaders: {},
      ),
      events: [
        CalendarEventItem(
          id: 'evt-1',
          title: 'Standup',
          date: formatDateKey(DateTime.now()),
          startHour: 9,
          endHour: 10,
        ),
      ],
    );
    final calendar = build(calendar: gateway);

    await calendar.restoreSession();

    expect(gateway.silentSignInCalls, 1);
    expect(gateway.signInCalls, 0);
    expect(state.todayCalendarEvents, hasLength(1));
  });

  test('restoring with nothing stored does nothing', () async {
    final gateway = FakeCalendarGateway();
    final calendar = build(calendar: gateway);

    await calendar.restoreSession();

    expect(gateway.silentSignInCalls, 1);
    expect(state.todayCalendarEvents, isEmpty);
    expect(snacks, isEmpty);
  });
}
