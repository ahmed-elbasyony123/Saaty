import 'dart:convert';

import 'package:http/http.dart' as http;

/// Tokens returned by the Google OAuth 2.0 token endpoint.
class GoogleOAuthTokens {
  final String accessToken;
  final String? refreshToken;
  final int expiresInSeconds;
  final List<String> scopes;

  const GoogleOAuthTokens({
    required this.accessToken,
    required this.expiresInSeconds,
    this.refreshToken,
    this.scopes = const [],
  });
}

/// A failure reported by a Google OAuth endpoint, carrying its `error` code.
///
/// `invalid_grant` is the one that matters to the app: the refresh token was
/// revoked or expired, so the stored session is dead and the user has to
/// reconnect.
class GoogleOAuthException implements Exception {
  final String code;

  const GoogleOAuthException(this.code);

  bool get isInvalidGrant => code == 'invalid_grant';

  @override
  String toString() => 'GoogleOAuthException($code)';
}

/// Seam: the Google OAuth endpoints — code exchange, token refresh, token
/// revocation and the userinfo lookup that names the connected account.
///
/// Faked in unit tests so no test reaches the network; the real one lives in
/// [HttpGoogleOAuthClient].
abstract class GoogleOAuthClient {
  Future<GoogleOAuthTokens> exchangeAuthorizationCode({
    required String code,
    required String codeVerifier,
    required String redirectUri,
    required String clientId,
    required String clientSecret,
  });

  Future<GoogleOAuthTokens> refreshAccessToken({
    required String refreshToken,
    required String clientId,
    required String clientSecret,
  });

  /// The email of the account behind [accessToken], or null when unknown.
  Future<String?> fetchEmail(String accessToken);

  /// Revokes a refresh or access token. Throws on transport failure.
  Future<void> revoke(String token);
}

/// Real Google endpoints over `package:http`.
class HttpGoogleOAuthClient implements GoogleOAuthClient {
  HttpGoogleOAuthClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client();

  static const String _tokenEndpoint = 'https://oauth2.googleapis.com/token';
  static const String _revokeEndpoint = 'https://oauth2.googleapis.com/revoke';
  static const String _userInfoEndpoint =
      'https://www.googleapis.com/oauth2/v2/userinfo';

  final http.Client _client;
  final Duration timeout;

  @override
  Future<GoogleOAuthTokens> exchangeAuthorizationCode({
    required String code,
    required String codeVerifier,
    required String redirectUri,
    required String clientId,
    required String clientSecret,
  }) {
    return _postToken({
      'grant_type': 'authorization_code',
      'code': code,
      'code_verifier': codeVerifier,
      'redirect_uri': redirectUri,
      'client_id': clientId,
      if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
    });
  }

  @override
  Future<GoogleOAuthTokens> refreshAccessToken({
    required String refreshToken,
    required String clientId,
    required String clientSecret,
  }) {
    return _postToken({
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
      'client_id': clientId,
      if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
    });
  }

  Future<GoogleOAuthTokens> _postToken(Map<String, String> body) async {
    final res = await _client
        .post(
          Uri.parse(_tokenEndpoint),
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: body,
        )
        .timeout(timeout);

    final Map<String, dynamic> json;
    try {
      json = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw GoogleOAuthException('http_${res.statusCode}');
    }

    final error = json['error'];
    if (error is String && error.isNotEmpty) {
      throw GoogleOAuthException(error);
    }
    final accessToken = json['access_token'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw GoogleOAuthException('missing_access_token');
    }
    final scope = json['scope'];
    return GoogleOAuthTokens(
      accessToken: accessToken,
      refreshToken: json['refresh_token'] as String?,
      expiresInSeconds: (json['expires_in'] as num?)?.toInt() ?? 3600,
      scopes: scope is String && scope.trim().isNotEmpty
          ? scope.trim().split(' ')
          : const [],
    );
  }

  @override
  Future<String?> fetchEmail(String accessToken) async {
    final res = await _client.get(
      Uri.parse(_userInfoEndpoint),
      headers: {'Authorization': 'Bearer $accessToken'},
    ).timeout(timeout);
    if (res.statusCode != 200) return null;
    try {
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final email = json['email'];
      return email is String && email.trim().isNotEmpty ? email.trim() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> revoke(String token) async {
    await _client
        .post(
          Uri.parse(_revokeEndpoint),
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'token': token},
        )
        .timeout(timeout);
  }
}
