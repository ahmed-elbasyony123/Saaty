import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:saaty_journal/platform/desktop/desktop_google_calendar_auth_adapter.dart';
import 'package:saaty_journal/platform/desktop/google_oauth_client.dart';
import 'package:saaty_journal/platform/desktop/system_browser_launcher.dart';
import 'package:saaty_journal/platform/secure_secret_store.dart';

/// Seam 5: the desktop Google Calendar OAuth boundary.
///
/// Everything here drives the adapter through its public interface
/// (`isConfigured`, `signIn`, `trySilentSignIn`, `getAuthHeaders`, `signOut`).
/// The loopback listener is real: each flow binds a socket on 127.0.0.1:0 and
/// the test plays the browser by issuing a real HTTP request to the redirect
/// URI. Only the two system boundaries are faked: the browser launcher and the
/// token endpoint client.
void main() {
  group('PKCE S256', () {
    test('matches the RFC 7636 appendix B vector', () {
      expect(
        codeChallengeS256('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
    });

    test('generates a verifier the RFC allows and a challenge derived from it',
        () {
      final pair = generatePkcePair();
      expect(pair.verifier.length, inInclusiveRange(43, 128));
      expect(
        RegExp(r'^[A-Za-z0-9\-._~]+$').hasMatch(pair.verifier),
        isTrue,
        reason: 'RFC 7636 §4.1 unreserved characters only',
      );
      expect(pair.challenge, codeChallengeS256(pair.verifier));
      expect(generatePkcePair().verifier, isNot(pair.verifier));
    });
  });

  group('unconfigured desktop adapter', () {
    test('reports unconfigured and never starts a flow without a client id',
        () async {
      final adapter = DesktopGoogleCalendarAuthAdapter(
        clientId: '',
        secrets: InMemorySecretStore(),
      );

      expect(adapter.isConfigured, isFalse);
      expect(await adapter.signIn(), isNull);
      expect(await adapter.trySilentSignIn(), isNull);
      expect(await adapter.getAuthHeaders(), isNull);
      expect(adapter.currentSession, isNull);
    });
  });

  group('authorization request', () {
    test('asks for the loopback redirect, the two scopes, S256 and offline',
        () {
      final uri = buildAuthorizationUri(
        clientId: 'client-123.apps.googleusercontent.com',
        redirectUri: Uri.parse('http://127.0.0.1:49152'),
        codeChallenge: 'challenge-value',
        state: 'state-value',
      );

      expect(uri.scheme, 'https');
      expect(uri.host, 'accounts.google.com');
      expect(uri.path, '/o/oauth2/v2/auth');
      expect(uri.queryParameters['response_type'], 'code');
      expect(
        uri.queryParameters['client_id'],
        'client-123.apps.googleusercontent.com',
      );
      expect(uri.queryParameters['redirect_uri'], 'http://127.0.0.1:49152');
      expect(uri.queryParameters['code_challenge'], 'challenge-value');
      expect(uri.queryParameters['code_challenge_method'], 'S256');
      expect(uri.queryParameters['state'], 'state-value');
      expect(uri.queryParameters['access_type'], 'offline');
      expect(uri.queryParameters['prompt'], 'consent');
      expect(
        uri.queryParameters['scope']!.split(' '),
        containsAll(<String>[
          'email',
          'https://www.googleapis.com/auth/calendar.events',
        ]),
      );
    });
  });

  group('loopback sign-in', () {
    late _FakeOAuthClient oauth;
    late _FakeLauncher launcher;
    late InMemorySecretStore secrets;
    late DesktopGoogleCalendarAuthAdapter adapter;

    setUp(() {
      oauth = _FakeOAuthClient();
      launcher = _FakeLauncher();
      secrets = InMemorySecretStore();
      adapter = DesktopGoogleCalendarAuthAdapter(
        clientId: 'desktop-client.apps.googleusercontent.com',
        clientSecret: 'desktop-secret',
        secrets: secrets,
        oauthClient: oauth,
        launcher: launcher,
      );
    });

    test('exchanges the captured code with the PKCE verifier and persists it',
        () async {
      final signIn = adapter.signIn();
      final authUri = await launcher.nextUri();

      expect(authUri.host, 'accounts.google.com');
      final redirect = Uri.parse(authUri.queryParameters['redirect_uri']!);
      expect(redirect.host, '127.0.0.1');
      expect(redirect.port, greaterThan(0));

      final page = await http.get(redirect.replace(queryParameters: {
        'code': 'the-auth-code',
        'state': authUri.queryParameters['state']!,
      }));
      expect(page.statusCode, 200);
      expect(page.body, contains('dir="rtl"'));
      expect(page.body, contains('تم ربط حساب Google'));

      final session = await signIn;
      expect(session, isNotNull);
      expect(session!.email, 'ahmed@example.com');
      expect(session.authHeaders['Authorization'], 'Bearer access-1');
      expect(adapter.isSignedIn, isTrue);

      final exchange = oauth.exchanges.single;
      expect(exchange.code, 'the-auth-code');
      expect(exchange.clientId, 'desktop-client.apps.googleusercontent.com');
      expect(exchange.clientSecret, 'desktop-secret');
      expect(exchange.redirectUri, redirect.toString());

      // The verifier really is the pre-image of the challenge the browser saw.
      final challenge = authUri.queryParameters['code_challenge']!;
      final recomputed = base64Url
          .encode(sha256.convert(utf8.encode(exchange.codeVerifier)).bytes)
          .replaceAll('=', '');
      expect(recomputed, challenge);

      final stored = jsonDecode(
        (await secrets.read(SecretKeys.googleOAuthTokens))!,
      ) as Map<String, dynamic>;
      expect(stored['access_token'], 'access-1');
      expect(stored['refresh_token'], 'refresh-1');
      expect(stored['email'], 'ahmed@example.com');
      expect(stored['expires_at'], isA<int>());
      expect(
        stored['scopes'],
        contains('https://www.googleapis.com/auth/calendar.events'),
      );

      expect(
        await adapter.getAuthHeaders(),
        {'Authorization': 'Bearer access-1'},
      );
    });

    test('a browser that never opens ends the flow without a session',
        () async {
      launcher.result = false;

      expect(await adapter.signIn(), isNull);
      expect(oauth.exchanges, isEmpty);
      expect(await secrets.read(SecretKeys.googleOAuthTokens), isNull);
    });

    test('rejects a redirect whose CSRF state does not match', () async {
      final signIn = adapter.signIn();
      final authUri = await launcher.nextUri();
      final redirect = Uri.parse(authUri.queryParameters['redirect_uri']!);

      final page = await http.get(redirect.replace(queryParameters: {
        'code': 'stolen-code',
        'state': 'not-the-state-we-sent',
      }));

      expect(page.body, contains('لم يكتمل ربط حساب Google'));
      expect(await signIn, isNull);
      expect(oauth.exchanges, isEmpty);
      expect(await secrets.read(SecretKeys.googleOAuthTokens), isNull);
    });

    test('treats a cancelled consent screen as no session', () async {
      final signIn = adapter.signIn();
      final authUri = await launcher.nextUri();
      final redirect = Uri.parse(authUri.queryParameters['redirect_uri']!);

      final page = await http.get(redirect.replace(queryParameters: {
        'error': 'access_denied',
        'state': authUri.queryParameters['state']!,
      }));

      expect(page.body, contains('لم يكتمل ربط حساب Google'));
      expect(await signIn, isNull);
      expect(oauth.exchanges, isEmpty);
    });

    test('gives up when the browser never comes back and frees the port',
        () async {
      final quick = DesktopGoogleCalendarAuthAdapter(
        clientId: 'desktop-client.apps.googleusercontent.com',
        secrets: secrets,
        oauthClient: oauth,
        launcher: launcher,
        signInTimeout: const Duration(milliseconds: 200),
      );

      final signIn = quick.signIn();
      final authUri = await launcher.nextUri();
      final port = Uri.parse(authUri.queryParameters['redirect_uri']!).port;

      expect(await signIn, isNull);
      expect(oauth.exchanges, isEmpty);

      final rebound = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      await rebound.close();
    });

    test('cancelling a pending flow ends it without a session', () async {
      final signIn = adapter.signIn();
      final authUri = await launcher.nextUri();
      final port = Uri.parse(authUri.queryParameters['redirect_uri']!).port;

      adapter.cancelSignIn();

      expect(await signIn, isNull);
      expect(oauth.exchanges, isEmpty);
      final rebound = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      await rebound.close();
    });

    test('every flow asks with a fresh state', () async {
      final states = <String>[];
      for (var i = 0; i < 2; i++) {
        final signIn = adapter.signIn();
        final authUri = await launcher.nextUri();
        states.add(authUri.queryParameters['state']!);
        final redirect = Uri.parse(authUri.queryParameters['redirect_uri']!);
        await http.get(redirect.replace(queryParameters: {
          'code': 'code-$i',
          'state': states.last,
        }));
        expect(await signIn, isNotNull);
      }
      expect(states.first, isNot(states.last));
      expect(states.first.length, greaterThanOrEqualTo(16));
    });
  });

  group('stored session lifecycle', () {
    late _FakeOAuthClient oauth;
    late InMemorySecretStore secrets;
    late DateTime now;

    setUp(() {
      oauth = _FakeOAuthClient();
      secrets = InMemorySecretStore();
      now = DateTime.utc(2026, 12, 24, 12);
    });

    Future<void> seed({
      required DateTime expiresAt,
      String accessToken = 'stored-access',
      String? refreshToken = 'stored-refresh',
    }) {
      return secrets.write(
        SecretKeys.googleOAuthTokens,
        jsonEncode({
          'access_token': accessToken,
          if (refreshToken != null) 'refresh_token': refreshToken,
          'expires_at': expiresAt.millisecondsSinceEpoch,
          'email': 'ahmed@example.com',
          'scopes': [
            'email',
            'https://www.googleapis.com/auth/calendar.events',
          ],
        }),
      );
    }

    DesktopGoogleCalendarAuthAdapter build({Duration? timeout}) {
      return DesktopGoogleCalendarAuthAdapter(
        clientId: 'desktop-client.apps.googleusercontent.com',
        secrets: secrets,
        oauthClient: oauth,
        launcher: _FakeLauncher(),
        clock: () => now,
        signInTimeout: timeout ?? const Duration(seconds: 5),
      );
    }

    test('silently reuses a stored access token that is still fresh', () async {
      await seed(expiresAt: now.add(const Duration(hours: 1)));
      final adapter = build();

      final session = await adapter.trySilentSignIn();

      expect(session?.email, 'ahmed@example.com');
      expect(await adapter.getAuthHeaders(), {
        'Authorization': 'Bearer stored-access',
      });
      expect(oauth.refreshed, isEmpty);
    });

    test('refreshes an expired access token before the next call', () async {
      await seed(expiresAt: now.subtract(const Duration(minutes: 5)));
      oauth.refreshedTokens = GoogleOAuthTokens(
        accessToken: 'refreshed-access',
        expiresInSeconds: 3600,
        scopes: const ['email'],
      );
      final adapter = build();
      await adapter.trySilentSignIn();

      final headers = await adapter.getAuthHeaders();

      expect(headers, {'Authorization': 'Bearer refreshed-access'});
      expect(oauth.refreshed, ['stored-refresh']);
      final stored = jsonDecode(
        (await secrets.read(SecretKeys.googleOAuthTokens))!,
      ) as Map<String, dynamic>;
      expect(stored['access_token'], 'refreshed-access');
      expect(stored['refresh_token'], 'stored-refresh');
      expect(
        DateTime.fromMillisecondsSinceEpoch(stored['expires_at'] as int).toUtc(),
        now.add(const Duration(hours: 1)),
      );
      expect(adapter.needsReconnect, isFalse);
    });

    test('an invalid_grant refresh clears the session and asks to reconnect',
        () async {
      await seed(expiresAt: now.subtract(const Duration(minutes: 5)));
      final adapter = build();
      expect(await adapter.trySilentSignIn(), isNull);
      expect(adapter.needsReconnect, isTrue);

      expect(await adapter.getAuthHeaders(), isNull);
      expect(adapter.isSignedIn, isFalse);
      expect(await secrets.read(SecretKeys.googleOAuthTokens), isNull);
      expect(adapter.needsReconnect, isTrue);
    });

    test('a stored session with no refresh token cannot be revived', () async {
      await seed(
        expiresAt: now.subtract(const Duration(minutes: 5)),
        refreshToken: null,
      );
      final adapter = build();

      expect(await adapter.trySilentSignIn(), isNull);
      expect(adapter.needsReconnect, isTrue);
      expect(oauth.refreshed, isEmpty);
    });

    test('signing out revokes the refresh token and clears storage', () async {
      await seed(expiresAt: now.add(const Duration(hours: 1)));
      final adapter = build();
      await adapter.trySilentSignIn();

      await adapter.signOut();

      expect(oauth.revoked, ['stored-refresh']);
      expect(await secrets.read(SecretKeys.googleOAuthTokens), isNull);
      expect(adapter.isSignedIn, isFalse);
      expect(adapter.needsReconnect, isFalse);
      expect(await adapter.getAuthHeaders(), isNull);
    });
  });
}

class _Exchange {
  final String code;
  final String codeVerifier;
  final String redirectUri;
  final String clientId;
  final String clientSecret;

  const _Exchange({
    required this.code,
    required this.codeVerifier,
    required this.redirectUri,
    required this.clientId,
    required this.clientSecret,
  });
}

class _FakeOAuthClient implements GoogleOAuthClient {
  final List<_Exchange> exchanges = [];
  final List<String> refreshed = [];
  final List<String> revoked = [];
  String? email = 'ahmed@example.com';
  GoogleOAuthTokens tokens = const GoogleOAuthTokens(
    accessToken: 'access-1',
    refreshToken: 'refresh-1',
    expiresInSeconds: 3600,
    scopes: ['email', 'https://www.googleapis.com/auth/calendar.events'],
  );
  GoogleOAuthTokens? refreshedTokens;

  @override
  Future<GoogleOAuthTokens> exchangeAuthorizationCode({
    required String code,
    required String codeVerifier,
    required String redirectUri,
    required String clientId,
    required String clientSecret,
  }) async {
    exchanges.add(_Exchange(
      code: code,
      codeVerifier: codeVerifier,
      redirectUri: redirectUri,
      clientId: clientId,
      clientSecret: clientSecret,
    ));
    return tokens;
  }

  @override
  Future<GoogleOAuthTokens> refreshAccessToken({
    required String refreshToken,
    required String clientId,
    required String clientSecret,
  }) async {
    refreshed.add(refreshToken);
    final next = refreshedTokens;
    if (next == null) {
      throw const GoogleOAuthException('invalid_grant');
    }
    return next;
  }

  @override
  Future<String?> fetchEmail(String accessToken) async => email;

  @override
  Future<void> revoke(String token) async => revoked.add(token);
}

class _FakeLauncher implements BrowserLauncher {
  final List<Uri> uris = [];
  final List<Uri> _queued = [];
  final List<Completer<Uri>> _waiters = [];
  bool result = true;

  @override
  Future<bool> open(Uri uri) async {
    uris.add(uri);
    if (_waiters.isNotEmpty) {
      _waiters.removeAt(0).complete(uri);
    } else {
      _queued.add(uri);
    }
    return result;
  }

  Future<Uri> nextUri() {
    if (_queued.isNotEmpty) return Future.value(_queued.removeAt(0));
    final waiter = Completer<Uri>();
    _waiters.add(waiter);
    return waiter.future;
  }
}
