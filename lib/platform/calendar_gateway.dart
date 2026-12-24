import '../models/app_models.dart';
import 'google_calendar_auth_adapter.dart';

/// What pushing a journal entry to Google Calendar actually did.
enum CalendarPushOutcome {
  /// The event was created or updated inside Google Calendar.
  synced,

  /// There was no usable Google session, so the entry was opened as a
  /// prefilled template in the user's browser. Nothing was written to their
  /// calendar, so the entry must not be recorded as synced.
  templateOpened,

  /// The push failed and nothing was written.
  failed,
}

/// Result of one push, kept free of transport types so the coordinators can be
/// driven by a fake.
class CalendarSyncResult {
  final CalendarPushOutcome outcome;
  final String? eventId;

  const CalendarSyncResult(this.outcome, this.eventId);

  /// True only when the event really exists in Google Calendar.
  bool get synced => outcome == CalendarPushOutcome.synced;

  /// True when the entry was only handed to the browser as a template.
  bool get templateOpened => outcome == CalendarPushOutcome.templateOpened;
}

/// Seam: the Google Calendar connection, as the coordinators need it.
///
/// Production is `GoogleCalendarSyncService`; tests use [FakeCalendarGateway].
abstract class CalendarGateway {
  bool get isSignedIn;
  CalendarAuthSession? get currentUser;

  /// The stored connection died and the user has to connect Google again.
  bool get needsReconnect;

  Future<CalendarAuthSession?> signIn();

  /// Reuses a connection stored on the device, without any UI.
  Future<CalendarAuthSession?> trySilentSignIn();

  Future<void> signOut();
  Future<List<CalendarEventItem>> fetchEventsForDate(DateTime date);
  Future<CalendarSyncResult> syncEntryToCalendar(JournalEntry entry);
}

/// Pure-Dart fake: no plugins, no network, records what it was asked to do.
class FakeCalendarGateway implements CalendarGateway {
  FakeCalendarGateway({
    bool isSignedIn = false,
    CalendarAuthSession? session,
    bool needsReconnect = false,
    List<CalendarEventItem> events = const [],
    this.pushOutcome = CalendarPushOutcome.failed,
    this.pushEventId,
  })  : _isSignedIn = isSignedIn,
        _session = session,
        _needsReconnect = needsReconnect,
        events = List<CalendarEventItem>.of(events);

  bool _isSignedIn;
  CalendarAuthSession? _session;
  bool _needsReconnect;

  /// What [fetchEventsForDate] returns.
  List<CalendarEventItem> events;

  /// What [syncEntryToCalendar] reports.
  CalendarPushOutcome pushOutcome;
  String? pushEventId;

  final List<DateTime> fetchedDates = [];
  final List<JournalEntry> pushed = [];
  int signInCalls = 0;
  int signOutCalls = 0;
  int silentSignInCalls = 0;

  @override
  bool get isSignedIn => _isSignedIn;

  @override
  CalendarAuthSession? get currentUser => _session;

  @override
  bool get needsReconnect => _needsReconnect;

  set needsReconnect(bool value) => _needsReconnect = value;

  @override
  Future<CalendarAuthSession?> signIn() async {
    signInCalls++;
    final session = _session;
    if (session != null) _isSignedIn = true;
    return session;
  }

  @override
  Future<CalendarAuthSession?> trySilentSignIn() async {
    silentSignInCalls++;
    final session = _session;
    if (session != null) _isSignedIn = true;
    return session;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _isSignedIn = false;
    _session = null;
  }

  @override
  Future<List<CalendarEventItem>> fetchEventsForDate(DateTime date) async {
    fetchedDates.add(date);
    return events;
  }

  @override
  Future<CalendarSyncResult> syncEntryToCalendar(JournalEntry entry) async {
    pushed.add(entry);
    return CalendarSyncResult(pushOutcome, pushEventId);
  }
}
