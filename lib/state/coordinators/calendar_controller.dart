import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../services/app_log.dart';
import '../../services/google_calendar_sync_service.dart';
import '../app_session_state.dart';
import '../session_hooks.dart';
import 'busy_hours.dart';

/// Owns the Google Calendar connection: sign-in, today's events cache and
/// pushing a journal entry out as a calendar event.
class CalendarController {
  CalendarController({
    required this.dependencies,
    required this.state,
    required this.hooks,
  });

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;

  Future<void> syncEntryToCalendar(JournalEntry entry) async {
    final res = await GoogleCalendarSyncService.instance
        .syncEntryToCalendar(entry);
    if (res.ok) {
      await dependencies.data.upsertEntry(
        entry.copyWith(
          syncedToCalendar: true,
          calendarEventId: res.eventId,
        ),
      );
      state.entries = await dependencies.data.getAllEntries();
      hooks.onChanged();
      hooks.showSnack('تمت الإضافة إلى Google Calendar ✓');
    }
  }

  Future<void> handleGoogleSignInToggle() async {
    if (GoogleCalendarSyncService.instance.isSignedIn) {
      await GoogleCalendarSyncService.instance.signOut();
      hooks.onChanged();
      hooks.showSnack('تم فصل حساب Google Calendar');
      return;
    }
    final user = await GoogleCalendarSyncService.instance.signIn();
    if (user != null) {
      await syncCalendarNow();
      hooks.showSnack('تم الربط بحساب ${user.email}');
    } else {
      hooks.showSnack(
        dependencies.capabilities.isAndroid
            ? 'تعذر تسجيل الدخول — تأكد من إعداد OAuth SHA-1 في Google Cloud'
            : 'مزامنة Google Calendar غير متاحة بعد على هذا النظام',
      );
    }
    hooks.onChanged();
  }

  Future<void> syncCalendarNow() async {
    try {
      final todayKey = formatDateKey(DateTime.now());
      final events = await GoogleCalendarSyncService.instance
          .fetchEventsForDate(DateTime.now());
      await dependencies.data.replaceCalendarEventsForDate(todayKey, events);
      await dependencies.reminders.scheduleHourlyReminders(
        state.settings,
        busyHours: busyHoursFor(events),
      );
      state.todayCalendarEvents = events;
      hooks.onChanged();
      hooks.showSnack('تمت مزامنة ${events.length} موعد من Google Calendar');
    } catch (e, st) {
      logError('syncCalendar', e, st);
      hooks.showSnack('تعذرت مزامنة Google Calendar');
    }
  }
}
