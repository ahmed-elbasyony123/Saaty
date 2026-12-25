import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../services/app_log.dart';
import '../flutter_secure_secret_store.dart';
import '../google_calendar_auth_adapter.dart';
import '../secure_secret_store.dart';
import 'google_oauth_client.dart';
import 'system_browser_launcher.dart';

/// Scopes the desktop flow asks for: the account email plus calendar events.
const List<String> desktopCalendarScopes = kGoogleCalendarScopes;

/// OAuth client id of the Google "Desktop app" client, injected at build time
/// with `--dart-define=GOOGLE_DESKTOP_CLIENT_ID=...`.
const String _defaultClientId = String.fromEnvironment(
  'GOOGLE_DESKTOP_CLIENT_ID',
  defaultValue: '',
);

/// Optional client secret of that same client (see the desktop OAuth doc for
/// whether Google requires it alongside a PKCE `code_verifier`).
const String _defaultClientSecret = String.fromEnvironment(
  'GOOGLE_DESKTOP_CLIENT_SECRET',
  defaultValue: '',
);

/// RFC 7636 `S256`: BASE64URL(SHA256(ASCII(verifier))) without padding.
String codeChallengeS256(String verifier) {
  final digest = sha256.convert(utf8.encode(verifier));
  return base64Url.encode(digest.bytes).replaceAll('=', '');
}

/// A PKCE verifier and the challenge derived from it.
class PkcePair {
  final String verifier;
  final String challenge;

  const PkcePair(this.verifier, this.challenge);
}

String _randomUrlSafeToken(int byteCount) {
  final random = Random.secure();
  final bytes = List<int>.generate(byteCount, (_) => random.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// A fresh verifier: 32 random bytes give the 43 characters RFC 7636 asks for.
PkcePair generatePkcePair() {
  final verifier = _randomUrlSafeToken(32);
  return PkcePair(verifier, codeChallengeS256(verifier));
}

/// The authorization request the system browser is sent to.
Uri buildAuthorizationUri({
  required String clientId,
  required Uri redirectUri,
  required String codeChallenge,
  required String state,
}) {
  return Uri.https(
    'accounts.google.com',
    '/o/oauth2/v2/auth',
    <String, String>{
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': redirectUri.toString(),
      'scope': desktopCalendarScopes.join(' '),
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
      'state': state,
      'access_type': 'offline',
      'prompt': 'consent',
    },
  );
}

/// What the app keeps in [SecureSecretStore] for the connected account.
class _StoredSession {
  final String accessToken;
  final String? refreshToken;
  final DateTime expiresAt;
  final String email;
  final List<String> scopes;

  const _StoredSession({
    required this.accessToken,
    required this.expiresAt,
    required this.email,
    required this.scopes,
    this.refreshToken,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'access_token': accessToken,
        if (refreshToken != null) 'refresh_token': refreshToken,
        'expires_at': expiresAt.millisecondsSinceEpoch,
        'email': email,
        'scopes': scopes,
      };

  static _StoredSession? fromJson(String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final accessToken = json['access_token'] as String? ?? '';
      final email = json['email'] as String? ?? '';
      final expiresAt = (json['expires_at'] as num?)?.toInt() ?? 0;
      final scopes = (json['scopes'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList();
      return _StoredSession(
        accessToken: accessToken,
        refreshToken: json['refresh_token'] as String?,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(expiresAt),
        email: email,
        scopes: scopes,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Desktop Google Calendar OAuth: RFC 8252 loopback redirect with PKCE `S256`,
/// the system browser for consent, and a refresh token kept in
/// [SecureSecretStore].
///
/// The two system boundaries ([BrowserLauncher] and [GoogleOAuthClient]) are
/// injected so the whole flow can be driven in tests without a browser or a
/// network. The loopback listener itself is real: it binds 127.0.0.1 on an
/// ephemeral port and answers the redirect with a small Arabic RTL page.
class DesktopGoogleCalendarAuthAdapter extends GoogleCalendarAuthAdapter {
  DesktopGoogleCalendarAuthAdapter({
    String? clientId,
    String? clientSecret,
    SecureSecretStore? secrets,
    GoogleOAuthClient? oauthClient,
    BrowserLauncher? launcher,
    this.signInTimeout = const Duration(minutes: 5),
    DateTime Function()? clock,
  })  : _clientId = (clientId ?? _defaultClientId).trim(),
        _clientSecret = (clientSecret ?? _defaultClientSecret).trim(),
        _secrets = secrets ?? FlutterSecureSecretStore(),
        _oauth = oauthClient ?? HttpGoogleOAuthClient(),
        _launcher = launcher ?? const ExternalBrowserLauncher(),
        _clock = clock ?? DateTime.now;

  final String _clientId;
  final String _clientSecret;
  final SecureSecretStore _secrets;
  final GoogleOAuthClient _oauth;
  final BrowserLauncher _launcher;
  final DateTime Function() _clock;

  /// How long the loopback waits for the browser to come back.
  final Duration signInTimeout;

  CalendarAuthSession? _session;
  bool _signingIn = false;
  bool _needsReconnect = false;
  Completer<String?>? _pendingCode;

  @override
  bool get needsReconnect => _needsReconnect;

  /// Ends a sign-in that is still waiting for the browser (the user closed the
  /// tab or changed their mind). The pending [signIn] resolves to null.
  void cancelSignIn() {
    final pending = _pendingCode;
    if (pending != null && !pending.isCompleted) pending.complete(null);
  }

  @override
  bool get isConfigured => _clientId.isNotEmpty;

  @override
  CalendarAuthSession? get currentSession => _session;

  @override
  Future<CalendarAuthSession?> signIn() async {
    if (!isConfigured || _signingIn) return null;
    _signingIn = true;
    HttpServer? server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final redirectUri = Uri.parse('http://127.0.0.1:${server.port}');
      final pkce = generatePkcePair();
      final state = _randomUrlSafeToken(24);

      final code = Completer<String?>();
      _pendingCode = code;
      server.listen((HttpRequest request) async {
        bool handled = false;
        bool accepted = false;
        String received = '';
        try {
          if (request.uri.path != '/') {
            request.response.statusCode = HttpStatus.notFound;
            await request.response.close();
            return;
          }
          handled = true;
          // Google either returns a code or an error (`access_denied` when the
          // user cancels). The state must match the one we sent, or the response
          // did not come from our own authorization request.
          final params = request.uri.queryParameters;
          received = params['code'] ?? '';
          final error = params['error'] ?? '';
          accepted = error.isEmpty &&
              received.isNotEmpty &&
              params['state'] == state;
          await _writeResultPage(request.response, ok: accepted);
        } catch (e, st) {
          logError('desktopCalendarOAuthCallback', e, st);
        } finally {
          if (handled && !code.isCompleted) {
            code.complete(accepted ? received : null);
          }
        }
      });

      final launched = await _launcher.open(
        buildAuthorizationUri(
          clientId: _clientId,
          redirectUri: redirectUri,
          codeChallenge: pkce.challenge,
          state: state,
        ),
      );
      if (!launched) return null;

      final authCode =
          await code.future.timeout(signInTimeout, onTimeout: () => null);
      if (authCode == null) return null;

      final tokens = await _oauth.exchangeAuthorizationCode(
        code: authCode,
        codeVerifier: pkce.verifier,
        redirectUri: redirectUri.toString(),
        clientId: _clientId,
        clientSecret: _clientSecret,
      );
      final email = await _oauth.fetchEmail(tokens.accessToken) ?? '';
      final stored = _StoredSession(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
        expiresAt: _clock().add(Duration(seconds: tokens.expiresInSeconds)),
        email: email,
        scopes: tokens.scopes,
      );
      await _persist(stored);
      _session = _sessionFor(stored);
      _needsReconnect = false;
      return _session;
    } catch (_) {
      return null;
    } finally {
      _signingIn = false;
      _pendingCode = null;
      await server?.close(force: true);
    }
  }

  @override
  Future<CalendarAuthSession?> trySilentSignIn() async {
    final token = await _validAccessToken();
    if (token == null) return null;
    return _session;
  }

  @override
  Future<void> signOut() async {
    final stored = await _readStored();
    _session = null;
    _needsReconnect = false;
    await _secrets.delete(SecretKeys.googleOAuthTokens);
    final token = stored?.refreshToken ?? stored?.accessToken;
    if (token == null || token.isEmpty) return;
    try {
      await _oauth.revoke(token);
    } catch (_) {
      // A revoked-offline token is already useless to us; the local session is
      // gone either way, so a failed revoke must not keep the user signed in.
    }
  }

  @override
  Future<Map<String, String>?> getAuthHeaders() async {
    final token = await _validAccessToken();
    if (token == null) return null;
    return {'Authorization': 'Bearer $token'};
  }

  /// The access token to call Google with, refreshed when it is about to
  /// expire. Null means there is no usable session.
  Future<String?> _validAccessToken() async {
    final stored = await _readStored();
    if (stored == null) {
      _session = null;
      return null;
    }
    if (_isFresh(stored)) {
      _session = _sessionFor(stored);
      return stored.accessToken;
    }
    final refreshToken = stored.refreshToken ?? '';
    if (refreshToken.isEmpty) {
      await _forgetSession();
      return null;
    }
    try {
      final tokens = await _oauth.refreshAccessToken(
        refreshToken: refreshToken,
        clientId: _clientId,
        clientSecret: _clientSecret,
      );
      final refreshed = _StoredSession(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken ?? refreshToken,
        expiresAt: _clock().add(Duration(seconds: tokens.expiresInSeconds)),
        email: stored.email,
        scopes: tokens.scopes.isEmpty ? stored.scopes : tokens.scopes,
      );
      await _persist(refreshed);
      _session = _sessionFor(refreshed);
      _needsReconnect = false;
      return refreshed.accessToken;
    } on GoogleOAuthException catch (e) {
      if (e.isInvalidGrant) await _forgetSession();
      return null;
    } catch (_) {
      return null;
    }
  }

  bool _isFresh(_StoredSession stored) =>
      stored.accessToken.isNotEmpty &&
      stored.expiresAt.isAfter(_clock().add(const Duration(seconds: 60)));

  /// Drops a session Google no longer honours and flags a reconnect.
  Future<void> _forgetSession() async {
    _session = null;
    _needsReconnect = true;
    await _secrets.delete(SecretKeys.googleOAuthTokens);
  }

  Future<_StoredSession?> _readStored() async {
    final raw = await _secrets.read(SecretKeys.googleOAuthTokens);
    if (raw == null || raw.isEmpty) return null;
    return _StoredSession.fromJson(raw);
  }

  Future<void> _persist(_StoredSession stored) =>
      _secrets.write(SecretKeys.googleOAuthTokens, jsonEncode(stored.toJson()));

  CalendarAuthSession _sessionFor(_StoredSession stored) => CalendarAuthSession(
        email: stored.email,
        authHeaders: {'Authorization': 'Bearer ${stored.accessToken}'},
      );

  Future<void> _writeResultPage(HttpResponse response, {required bool ok}) async {
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.html;
    response.write(ok ? _successPage : _failurePage);
    await response.close();
  }
}

const String _successPage = '''
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head><meta charset="utf-8"><title>تم الربط — ساعتي</title>
<style>body{font-family:"Segoe UI",Tahoma,Arial,sans-serif;background:#f8f7f4;color:#0f172a;display:flex;align-items:center;justify-content:center;height:100vh;margin:0}main{background:#fff;border-radius:20px;padding:32px;max-width:520px;text-align:center;box-shadow:0 10px 30px rgba(15,23,42,.08)}h1{font-size:22px;margin:0 0 12px}p{line-height:1.9;margin:0}</style>
</head>
<body><main><h1>تم ربط حساب Google بنجاح</h1>
<p>تقدر تقفل الصفحة دي وترجع لتطبيق ساعتي. المواعيد هتتزامن تلقائياً.</p></main></body>
</html>
''';

const String _failurePage = '''
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head><meta charset="utf-8"><title>لم يكتمل الربط — ساعتي</title>
<style>body{font-family:"Segoe UI",Tahoma,Arial,sans-serif;background:#f8f7f4;color:#0f172a;display:flex;align-items:center;justify-content:center;height:100vh;margin:0}main{background:#fff;border-radius:20px;padding:32px;max-width:520px;text-align:center;box-shadow:0 10px 30px rgba(15,23,42,.08)}h1{font-size:22px;margin:0 0 12px}p{line-height:1.9;margin:0}</style>
</head>
<body><main><h1>لم يكتمل ربط حساب Google</h1>
<p>ارجع لتطبيق ساعتي وأعد المحاولة من الإعدادات.</p></main></body>
</html>
''';
