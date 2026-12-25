import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../models/app_models.dart';
import '../platform/platform.dart';
import 'app_log.dart';

enum CalendarUpsertAction { create, update }

class GoogleCalendarSyncService implements CalendarGateway {
  GoogleCalendarSyncService._();
  static final GoogleCalendarSyncService instance =
      GoogleCalendarSyncService._();

  GoogleCalendarAuthAdapter get _auth => AppDependencies.current.calendarAuth;

  /// With an existing event id we update that event; without one we create.
  static CalendarUpsertAction calendarActionFor(String? eventId) {
    final id = eventId?.trim() ?? '';
    return id.isEmpty ? CalendarUpsertAction.create : CalendarUpsertAction.update;
  }

  /// A missing event (deleted by the user in Google Calendar) needs a new one.
  static bool shouldRecreateEvent(int statusCode) =>
      statusCode == 404 || statusCode == 410;

  @override
  CalendarAuthSession? get currentUser => _auth.currentSession;

  @override
  bool get isSignedIn => _auth.isSignedIn;

  @override
  bool get needsReconnect => _auth.needsReconnect;

  @override
  Future<CalendarAuthSession?> trySilentSignIn() => _auth.trySilentSignIn();

  @override
  Future<CalendarAuthSession?> signIn() => _auth.signIn();

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<List<CalendarEventItem>> fetchEventsForDate(DateTime date) async {
    final headers = await _auth.getAuthHeaders();
    if (headers == null) return [];
    final startOfDay = DateTime(date.year, date.month, date.day).toUtc();
    final endOfDay = startOfDay.add(const Duration(days: 1));

    final uri = Uri.https(
      'www.googleapis.com',
      '/calendar/v3/calendars/primary/events',
      {
        'timeMin': startOfDay.toIso8601String(),
        'timeMax': endOfDay.toIso8601String(),
        'singleEvents': 'true',
        'orderBy': 'startTime',
      },
    );

    final http.Response res;
    try {
      res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
    } catch (e, st) {
      logError('fetchEventsForDate', e, st);
      return [];
    }
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final items = (data['items'] as List<dynamic>? ?? []);
    final dateKey = formatDateKey(date);
    final result = <CalendarEventItem>[];

    for (final raw in items) {
      final item = raw as Map<String, dynamic>;
      final startStr = item['start']?['dateTime'] as String?;
      final endStr = item['end']?['dateTime'] as String?;
      if (startStr == null) continue;
      final startDt = DateTime.tryParse(startStr)?.toLocal();
      final endDt = endStr != null ? DateTime.tryParse(endStr)?.toLocal() : null;
      if (startDt == null) continue;
      result.add(
        CalendarEventItem(
          id: item['id'] as String? ?? 'ev_${startDt.millisecondsSinceEpoch}',
          date: dateKey,
          startHour: startDt.hour,
          endHour: () {
            if (endDt == null) return (startDt.hour + 1).clamp(1, 24);
            if (endDt.day != startDt.day && endDt.hour == 0) return 24;
            return endDt.hour <= startDt.hour
                ? (startDt.hour + 1).clamp(1, 24)
                : endDt.hour;
          }(),
          title: item['summary'] as String? ?? 'اجتماع في جوجل كالندر',
        ),
      );
    }
    return result;
  }

  /// Creates or updates the Google Calendar event of [entry].
  /// When [entry.calendarEventId] exists, the same event is updated and no
  /// duplicate is created. If the event was deleted in Google, a new one is
  /// created and its id is returned.
  @override
  Future<CalendarSyncResult> syncEntryToCalendar(JournalEntry entry) async {
    final headers = await _auth.getAuthHeaders();
    if (headers == null) {
      return _templateFallback(entry);
    }
    try {
      final parts = entry.date.split('-').map(int.parse).toList();
      final startDt = DateTime(parts[0], parts[1], parts[2], entry.hour, 0);
      final endDt = startDt.add(const Duration(hours: 1));
      final moodLine = (entry.mood != null && entry.mood!.trim().isNotEmpty)
          ? '\nمستوى التركيز: ${entry.mood}'
          : '';
      final body = jsonEncode({
        'summary': '[ساعتي - ${entry.category}] ${entry.text.length > 50 ? entry.text.substring(0, 50) : entry.text}',
        'description': '${entry.text}$moodLine',
        'start': {'dateTime': startDt.toUtc().toIso8601String()},
        'end': {'dateTime': endDt.toUtc().toIso8601String()},
      });
      final jsonHeaders = {
        ...headers,
        'Content-Type': 'application/json',
      };

      Future<http.Response> createNew() => http.post(
            Uri.https(
              'www.googleapis.com',
              '/calendar/v3/calendars/primary/events',
            ),
            headers: jsonHeaders,
            body: body,
          ).timeout(const Duration(seconds: 15));

      http.Response res;
      if (calendarActionFor(entry.calendarEventId) ==
          CalendarUpsertAction.update) {
        final eventId = Uri.encodeComponent(entry.calendarEventId!.trim());
        res = await http.patch(
          Uri.https(
            'www.googleapis.com',
            '/calendar/v3/calendars/primary/events/$eventId',
          ),
          headers: jsonHeaders,
          body: body,
        ).timeout(const Duration(seconds: 15));
        if (shouldRecreateEvent(res.statusCode)) {
          res = await createNew();
        }
      } else {
        res = await createNew();
      }

      if (res.statusCode < 200 || res.statusCode >= 300) {
        return CalendarSyncResult(
          CalendarPushOutcome.failed,
          entry.calendarEventId,
        );
      }
      String? eventId = entry.calendarEventId;
      try {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        eventId = data['id'] as String? ?? eventId;
      } catch (_) {
        // Keep the old id when the response has no JSON body.
      }
      return CalendarSyncResult(CalendarPushOutcome.synced, eventId);
    } catch (e, st) {
      logError('syncEntryToCalendar', e, st);
      return _templateFallback(entry);
    }
  }

  /// No Google session (or the call blew up): hand the entry to the browser as
  /// a prefilled template. Nothing is written to Google Calendar, so the
  /// result is never [CalendarPushOutcome.synced].
  Future<CalendarSyncResult> _templateFallback(JournalEntry entry) async {
    final opened = await openEntryInGoogleCalendar(entry);
    return CalendarSyncResult(
      opened ? CalendarPushOutcome.templateOpened : CalendarPushOutcome.failed,
      entry.calendarEventId,
    );
  }

  Future<bool> pushEntryToCalendar(JournalEntry entry) async {
    final res = await syncEntryToCalendar(entry);
    return res.synced;
  }

  static Future<bool> openEntryInGoogleCalendar(JournalEntry entry) async {
    final parts = entry.date.split('-');
    if (parts.length != 3) return false;
    final yi = int.tryParse(parts[0]);
    final mi = int.tryParse(parts[1]);
    final di = int.tryParse(parts[2]);
    if (yi == null || mi == null || di == null) return false;
    final startDt = DateTime(yi, mi, di, entry.hour);
    final endDt = startDt.add(const Duration(hours: 1));
    String fmtCal(DateTime dt) =>
        '${dt.year.toString().padLeft(4, '0')}'
        '${dt.month.toString().padLeft(2, '0')}'
        '${dt.day.toString().padLeft(2, '0')}'
        'T${dt.hour.toString().padLeft(2, '0')}0000';
    final dates = '${fmtCal(startDt)}/${fmtCal(endDt)}';

    final moodLine = (entry.mood != null && entry.mood!.trim().isNotEmpty)
        ? '\nالمزاج: ${entry.mood}'
        : '';
    final uri = Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': '[ساعتي - ${entry.category}] ${entry.text.length > 45 ? entry.text.substring(0, 45) : entry.text}',
      'details': '${entry.text}$moodLine',
      'dates': dates,
    });

    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }

  static Future<bool> openGoalInGoogleCalendar(Goal goal) async {
    final deadline =
        (goal.deadline ?? formatDateKey(DateTime.now())).replaceAll('-', '');
    final uri = Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': '🎯 موعد هدف: ${goal.title}',
      'details':
          'التصنيف: ${goal.category}\nالساعات المنجزة: ${goal.loggedHours} / ${goal.targetHours}',
      'dates': '$deadline/$deadline',
    });

    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}
