import 'package:google_sign_in/google_sign_in.dart';
import '../../services/app_log.dart';
import '../google_calendar_auth_adapter.dart';

/// Android Google Calendar OAuth adapter wrapping `GoogleSignIn` lazily so the
/// plugin is never constructed until used on Android.
class AndroidGoogleCalendarAuthAdapter extends GoogleCalendarAuthAdapter {
  AndroidGoogleCalendarAuthAdapter({String? serverClientId})
      : _serverClientId =
            serverClientId ?? const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  final String _serverClientId;
  GoogleSignIn? _googleSignIn;
  CalendarAuthSession? _session;

  GoogleSignIn get _client => _googleSignIn ??= GoogleSignIn(
        scopes: const [
          'email',
          'https://www.googleapis.com/auth/calendar.events',
        ],
        serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
      );

  @override
  bool get isConfigured => true;

  @override
  CalendarAuthSession? get currentSession {
    final user = _googleSignIn?.currentUser;
    if (user == null) return null;
    if (_session != null && _session!.email == user.email) return _session;
    return CalendarAuthSession(email: user.email, authHeaders: const {});
  }

  @override
  bool get isSignedIn => _googleSignIn?.currentUser != null;

  Future<CalendarAuthSession?> _toSession(GoogleSignInAccount? account) async {
    if (account == null) {
      _session = null;
      return null;
    }
    final headers = await account.authHeaders;
    final session = CalendarAuthSession(
      email: account.email,
      authHeaders: headers,
    );
    _session = session;
    return session;
  }

  @override
  Future<CalendarAuthSession?> trySilentSignIn() async {
    try {
      final account = await _client.signInSilently();
      return await _toSession(account);
    } catch (e, st) {
      logError('trySilentSignIn', e, st);
      return null;
    }
  }

  @override
  Future<CalendarAuthSession?> signIn() async {
    try {
      final account = await _client.signIn();
      return await _toSession(account);
    } catch (e, st) {
      logError('googleSignIn', e, st);
      return null;
    }
  }

  @override
  Future<void> signOut() async {
    _session = null;
    try {
      await _client.signOut();
    } catch (e, st) {
      logError('googleSignOut', e, st);
    }
  }

  @override
  Future<Map<String, String>?> getAuthHeaders() async {
    final user = _googleSignIn?.currentUser;
    if (user == null) return null;
    final headers = await user.authHeaders;
    _session = CalendarAuthSession(email: user.email, authHeaders: headers);
    return headers;
  }
}
