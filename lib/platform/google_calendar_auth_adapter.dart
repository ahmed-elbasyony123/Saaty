/// Seam 5: Cross-platform Google Calendar OAuth boundary.
///
/// Android uses lazy `GoogleSignIn`; desktop uses RFC 8252 loopback OAuth2 +
/// PKCE `S256` (implemented in #36).
/// Shared OAuth scopes for Google Calendar sync on Android and desktop.
const List<String> kGoogleCalendarScopes = <String>[
  'email',
  'https://www.googleapis.com/auth/calendar.events',
];

class CalendarAuthSession {
  final String email;
  final Map<String, String> authHeaders;

  const CalendarAuthSession({
    required this.email,
    required this.authHeaders,
  });
}

abstract class GoogleCalendarAuthAdapter {
  bool get isConfigured;
  CalendarAuthSession? get currentSession;
  bool get isSignedIn => currentSession != null;

  /// True when a stored connection died and the user has to connect again
  /// (Google answered `invalid_grant`, so the refresh token is gone).
  /// Adapters that cannot detect that state stay false.
  bool get needsReconnect => false;

  Future<CalendarAuthSession?> trySilentSignIn();
  Future<CalendarAuthSession?> signIn();
  Future<void> signOut();
  Future<Map<String, String>?> getAuthHeaders();
}

class NoopGoogleCalendarAuthAdapter extends GoogleCalendarAuthAdapter {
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
