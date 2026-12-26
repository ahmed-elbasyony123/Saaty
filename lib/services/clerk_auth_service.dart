import 'dart:async';
import 'dart:io';

import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../platform/clerk_session_directory.dart';
import 'app_log.dart';
import 'clerk_session_persistor.dart';

/// Holds the current Clerk session so services can read the user id and token.
class ClerkAuthService {
  ClerkAuthService._();

  static final ClerkAuthService instance = ClerkAuthService._();

  /// Clerk publishable key set with --dart-define=CLERK_PUBLISHABLE_KEY=...
  static const String publishableKey = String.fromEnvironment(
    'CLERK_PUBLISHABLE_KEY',
    defaultValue: '',
  );

  /// Clerk login is active only when a publishable key is set.
  static bool get isConfigured => publishableKey.trim().isNotEmpty;

  /// Feature flag gating Android native Google Sign-In (`idToken` exchanged
  /// directly with Clerk instead of opening the browser). Kept `false` until
  /// the Android OAuth client SHA-1 and Clerk's Google One Tap / native
  /// credentials are verified. Enable with:
  /// `--dart-define=ENABLE_NATIVE_GOOGLE_SIGN_IN=true`.
  static const bool nativeGoogleSignInEnabled = bool.fromEnvironment(
    'ENABLE_NATIVE_GOOGLE_SIGN_IN',
    defaultValue: false,
  );

  /// Optional callback registered by SaatyApp to re-probe internet and mount
  /// ClerkAuth when the device comes back online.
  VoidCallback? onRetryConnection;

  ClerkAuthState? _auth;
  StreamSubscription<dynamic>? _tokenSub;
  final StreamController<String> _tokenStreamController =
      StreamController<String>.broadcast();

  ClerkAuthState? get authState => _auth;

  /// Emits each freshly rotated Clerk session JWT as `clerk_auth` refreshes it
  /// (~10s before the 60s expiry). Listeners such as Realtime subscribe here
  /// instead of polling before Clerk's cache rotates.
  Stream<String> get sessionTokenStream => _tokenStreamController.stream;

  bool get isSignedIn => _auth?.user != null;

  String? get userId => _auth?.user?.id;

  /// Safe lookup of [ClerkAuthState] that returns null when the app is running
  /// offline (where [ClerkAuth] is intentionally skipped so startup never hangs).
  static ClerkAuthState? maybeOf(BuildContext context) {
    try {
      return ClerkAuth.of(context);
    } catch (_) {
      return null;
    }
  }

  void attach(ClerkAuthState auth) {
    if (identical(_auth, auth)) return;
    _tokenSub?.cancel();
    _auth = auth;
    _tokenSub = auth.sessionTokenStream.listen(
      (token) {
        final jwt = token.jwt.trim();
        if (jwt.isNotEmpty) {
          _tokenStreamController.add(jwt);
        }
      },
      onError: (_) {},
    );
  }

  void detach(ClerkAuthState auth) {
    if (identical(_auth, auth)) {
      _tokenSub?.cancel();
      _tokenSub = null;
      _auth = null;
    }
  }

  /// Returns the Clerk session token for Supabase, or null when signed out.
  Future<String?> sessionToken() async {
    final auth = _auth;
    if (auth == null || auth.user == null) return null;
    try {
      final token = await auth.sessionToken();
      final jwt = token.jwt.trim();
      return jwt.isEmpty ? null : jwt;
    } catch (_) {
      return null;
    }
  }

  /// Signs out of Clerk (best-effort when offline) and wipes the persisted
  /// `clerk_sdk.json` session file so a local device reset leaves no account
  /// behind.
  Future<void> signOutAndClearSession() async {
    final auth = _auth;
    if (auth != null) {
      try {
        if (auth.user != null) {
          await auth.signOut();
        }
      } catch (e, st) {
        logError('clerkSignOut', e, st);
      }
      final persistor = auth.config.persistor;
      if (persistor is SaatyClerkPersistor) {
        await persistor.clear();
        return;
      }
    }
    try {
      final dir = await ClerkSessionDirectory.resolve();
      final file = File(p.join(dir.path, ClerkSessionDirectory.fileName));
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e, st) {
      logError('clerkSessionDelete', e, st);
    }
  }
}
