/// Result returned by a native Google Sign-In prompt containing an ID token
/// suitable for Clerk's `idTokenSignIn` / `idTokenSignUp` flow.
class GoogleIdTokenResult {
  const GoogleIdTokenResult({
    required this.idToken,
    this.firstName,
    this.lastName,
  });

  final String idToken;
  final String? firstName;
  final String? lastName;

  /// Splits a Google account display name into optional first/last names for
  /// `idTokenSignUp`. Returns `(null, null)` when blank.
  static (String?, String?) splitDisplayName(String? displayName) {
    final trimmed = displayName?.trim() ?? '';
    if (trimmed.isEmpty) return (null, null);
    final parts = trimmed.split(RegExp(r'\s+'));
    final first = parts.first;
    final last = parts.length > 1 ? parts.sublist(1).join(' ') : null;
    return (first, last);
  }
}

/// OS-neutral seam for requesting a native Google ID token (Android only).
///
/// Desktop uses the external-browser OAuth flow instead and keeps the no-op
/// implementation.
abstract class GoogleIdTokenProvider {
  const GoogleIdTokenProvider();

  /// True when the native provider has the server client ID required to mint
  /// an ID token that Clerk can verify.
  bool get isConfigured;

  /// Launches the native account picker and returns the ID token, or `null`
  /// when the user cancels. Throws on unrecoverable platform errors.
  Future<GoogleIdTokenResult?> requestIdToken();

  /// Clears any cached Google Sign-In session on the device.
  Future<void> signOut();
}

/// No-op provider used on desktop, web, and unit tests.
class NoopGoogleIdTokenProvider extends GoogleIdTokenProvider {
  const NoopGoogleIdTokenProvider();

  @override
  bool get isConfigured => false;

  @override
  Future<GoogleIdTokenResult?> requestIdToken() async => null;

  @override
  Future<void> signOut() async {}
}
