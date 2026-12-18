import 'dart:convert';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../models/app_models.dart';
import 'app_log.dart';

enum CalendarUpsertAction { create, update }

class CalendarSyncResult {
  final bool ok;
  final String? eventId;
  const CalendarSyncResult(this.ok, this.eventId);
}

class GoogleCalendarSyncService {
  GoogleCalendarSyncService._();
  static final GoogleCalendarSyncService instance =
      GoogleCalendarSyncService._();

  // Set with: --dart-define=GOOGLE_SERVER_CLIENT_ID=<web client id>
  static const String _serverClientId =
      String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const [
      'email',
      'https://www.googleapis.com/auth/calendar.events',
    ],
    serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
  );

  /// With an existing event id we update that event; without one we create.
  static CalendarUpsertAction calendarActionFor(String? eventId) {
    final id = eventId?.trim() ?? '';
    return id.isEmpty ? CalendarUpsertAction.create : CalendarUpsertAction.update;
  }

  /// A missing event (deleted by the user in Google Calendar) needs a new one.
  static bool shouldRecreateEvent(int statusCode) =>
      statusCode == 404 || statusCode == 410;

  GoogleSignInAccount? get currentUser => _googleSignIn.currentUser;
  bool get isSignedIn => _googleSignIn.currentUser != null;

  Future<GoogleSignInAccount?> trySilentSignIn() async {
    try {
      return await _googleSignIn.signInSilently();
    } catch (e, st) {
      logError('trySilentSignIn', e, st);
      return null;
    }
  }

  Future<GoogleSignInAccount?> signIn() async {
    try {
      return await _googleSignIn.signIn();
    } catch (e, st) {
      logError('googleSignIn', e, st);
      return null;
    }
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (e, st) {
      logError('googleSignOut', e, st);
    }
  }

  Future<List<CalendarEventItem>> fetchEventsForDate(DateTime date) async {
    final user = _googleSignIn.currentUser;
    if (user == null) return [];
    final headers = await user.authHeaders;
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
  Future<CalendarSyncResult> syncEntryToCalendar(JournalEntry entry) async {
    final user = _googleSignIn.currentUser;
    if (user == null) {
      final opened = await openEntryInGoogleCalendar(entry);
      return CalendarSyncResult(opened, entry.calendarEventId);
    }
    try {
      final headers = await user.authHeaders;
      final parts = entry.date.split('-').map(int.parse).toList();
      final startDt = DateTime(parts[0], parts[1], parts[2], entry.hour, 0);
      final endDt = startDt.add(const Duration(hours: 1));
      final body = jsonEncode({
        'summary': '[ساعتي - ${entry.category}] ${entry.text.length > 50 ? entry.text.substring(0, 50) : entry.text}',
        'description': '${entry.text}\nمستوى التركيز: ${entry.mood}',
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
        return CalendarSyncResult(false, entry.calendarEventId);
      }
      String? eventId = entry.calendarEventId;
      try {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        eventId = data['id'] as String? ?? eventId;
      } catch (_) {
        // Keep the old id when the response has no JSON body.
      }
      return CalendarSyncResult(true, eventId);
    } catch (e, st) {
      logError('syncEntryToCalendar', e, st);
      final opened = await openEntryInGoogleCalendar(entry);
      return CalendarSyncResult(opened, entry.calendarEventId);
    }
  }

  Future<bool> pushEntryToCalendar(JournalEntry entry) async {
    final res = await syncEntryToCalendar(entry);
    return res.ok;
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

    final uri = Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': '[ساعتي - ${entry.category}] ${entry.text.length > 45 ? entry.text.substring(0, 45) : entry.text}',
      'details': '${entry.text}\nالمزاج: ${entry.mood}',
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
