import '../google_calendar_auth_adapter.dart';

/// Desktop Google Calendar OAuth stub (RFC 8252 loopback + PKCE `S256`
/// implemented in #36).
class DesktopGoogleCalendarAuthAdapter extends GoogleCalendarAuthAdapter {
  @override
  bool get isConfigured => false;

  @override
  CalendarAuthSession? get currentSession => null;

  @override
  Future<CalendarAuthSession?> trySilentSignIn() async => null;

  @override
  Future<CalendarAuthSession?> signIn() async => null;

  @override
  Future<void> signOut() async {}

  @override
  Future<Map<String, String>?> getAuthHeaders() async => null;
}
