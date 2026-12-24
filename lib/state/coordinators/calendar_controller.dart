import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../services/app_log.dart';
import '../app_session_state.dart';
import '../session_hooks.dart';
import 'busy_hours.dart';

/// Owns the Google Calendar connection: sign-in, today's events cache and
/// pushing a journal entry out as a calendar event.
///
/// The Google connection arrives through [AppDependencies.calendar], so these
/// paths run in tests against a fake instead of the real singleton.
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
    final res = await dependencies.calendar.syncEntryToCalendar(entry);
    if (res.synced) {
      await dependencies.data.upsertEntry(
        entry.copyWith(
          syncedToCalendar: true,
          calendarEventId: res.eventId,
        ),
      );
      state.entries = await dependencies.data.getAllEntries();
      hooks.onChanged();
      hooks.showSnack('تمت الإضافة إلى Google Calendar ✓');
      return;
    }
    if (res.templateOpened) {
      // The browser opened a prefilled template: the user still has to save it
      // in Google Calendar, so this entry is not synced.
      hooks.showSnack(
        'تم فتح Google Calendar في المتصفح — اضغط حفظ هناك لإضافة الموعد',
      );
    }
  }

  /// Brings back a Google connection stored on the device at startup. Android
  /// restores through GoogleSignIn itself; desktop reads its refresh token from
  /// secure storage, so without this a Windows user would have to sign in
  /// again on every launch.
  Future<void> restoreSession() async {
    if (dependencies.calendar.isSignedIn) return;
    try {
      final session = await dependencies.calendar.trySilentSignIn();
      if (session == null) return;
      await syncCalendarNow();
    } catch (e, st) {
      logError('restoreCalendarSession', e, st);
    }
  }

  Future<void> handleGoogleSignInToggle() async {
    if (dependencies.calendar.isSignedIn) {
      await dependencies.calendar.signOut();
      hooks.onChanged();
      hooks.showSnack('تم فصل حساب Google Calendar');
      return;
    }
    final user = await dependencies.calendar.signIn();
    if (user != null) {
      await syncCalendarNow();
      hooks.showSnack('تم الربط بحساب ${user.email}');
    } else {
      hooks.showSnack(_signInFailureCopy());
    }
    hooks.onChanged();
  }

  /// Why sign-in did not complete, in copy that fits the platform: Android
  /// still needs the OAuth SHA-1 fingerprint, desktop needs its client id.
  String _signInFailureCopy() {
    if (dependencies.capabilities.isAndroid) {
      return 'تعذر تسجيل الدخول — تأكد من إعداد OAuth SHA-1 في Google Cloud';
    }
    if (!dependencies.calendarAuth.isConfigured) {
      return 'مزامنة Google Calendar غير مُهيّأة — يلزم GOOGLE_DESKTOP_CLIENT_ID';
    }
    return 'تعذر تسجيل الدخول إلى Google — أكمل الخطوات في المتصفح وأعد المحاولة';
  }

  Future<void> syncCalendarNow() async {
    try {
      final todayKey = formatDateKey(DateTime.now());
      final events = await dependencies.calendar
          .fetchEventsForDate(DateTime.now());
      if (dependencies.calendar.needsReconnect) {
        // Google no longer honours the stored refresh token. Keep the cached
        // events rather than replacing them with an empty list, and ask the
        // user to connect again.
        hooks.onChanged();
        hooks.showSnack('انتهت صلاحية الربط بحساب Google — أعد الربط من الإعدادات');
        return;
      }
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
