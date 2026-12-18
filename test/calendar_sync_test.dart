import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/google_calendar_sync_service.dart';

void main() {
  group('calendar event id decision', () {
    test('no event id means create', () {
      expect(
        GoogleCalendarSyncService.calendarActionFor(null),
        CalendarUpsertAction.create,
      );
      expect(
        GoogleCalendarSyncService.calendarActionFor('  '),
        CalendarUpsertAction.create,
      );
    });

    test('existing event id means update', () {
      expect(
        GoogleCalendarSyncService.calendarActionFor('evt_123'),
        CalendarUpsertAction.update,
      );
    });

    test('missing Google event (404 or 410) is created again', () {
      expect(GoogleCalendarSyncService.shouldRecreateEvent(404), isTrue);
      expect(GoogleCalendarSyncService.shouldRecreateEvent(410), isTrue);
      expect(GoogleCalendarSyncService.shouldRecreateEvent(403), isFalse);
      expect(GoogleCalendarSyncService.shouldRecreateEvent(200), isFalse);
    });
  });

  test('JournalEntry keeps calendarEventId in DB map and copyWith', () {
    final e = JournalEntry(
      id: 'e1',
      date: '2026-01-01',
      hour: 9,
      text: 'عمل',
      category: 'عمل',
      mood: '😊',
      calendarEventId: 'evt_1',
    );
    expect(e.toDbMap()['calendar_event_id'], 'evt_1');
    expect(e.copyWith(text: 'جديد').calendarEventId, 'evt_1');
    final back = JournalEntry.fromDbMap(e.toDbMap());
    expect(back.calendarEventId, 'evt_1');
  });
}
