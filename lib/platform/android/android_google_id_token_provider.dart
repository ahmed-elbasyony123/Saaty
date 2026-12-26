import 'package:google_sign_in/google_sign_in.dart';

import '../../services/app_log.dart';
import '../google_id_token_provider.dart';

/// Android native Google Sign-In provider backed by `google_sign_in`.
///
/// Kept under `lib/platform/android/` so no `package:google_sign_in` import
/// leaks into shared code. Constructed lazily so the plugin is never touched
/// until the user taps the native Google button.
class AndroidGoogleIdTokenProvider extends GoogleIdTokenProvider {
  AndroidGoogleIdTokenProvider({String? serverClientId})
      : _serverClientId = (serverClientId ??
                const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'))
            .trim();

  final String _serverClientId;
  GoogleSignIn? _googleSignIn;

  GoogleSignIn get _client => _googleSignIn ??= GoogleSignIn(
        scopes: const ['email', 'profile'],
        serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
      );

  @override
  bool get isConfigured => _serverClientId.isNotEmpty;

  @override
  Future<GoogleIdTokenResult?> requestIdToken() async {
    if (!isConfigured) return null;
    final account = await _client.signIn();
    if (account == null) return null;
    final auth = await account.authentication;
    final token = auth.idToken?.trim() ?? '';
    if (token.isEmpty) {
      throw StateError(
        'لم يرجع حساب Google رمز تحقق (idToken). تأكد من مطابقة Web Client ID وSHA-1.',
      );
    }
    final (firstName, lastName) =
        GoogleIdTokenResult.splitDisplayName(account.displayName);
    return GoogleIdTokenResult(
      idToken: token,
      firstName: firstName,
      lastName: lastName,
    );
  }

  @override
  Future<void> signOut() async {
    try {
      await _googleSignIn?.signOut();
    } catch (e, st) {
      logError('googleIdTokenSignOut', e, st);
    }
  }
}
