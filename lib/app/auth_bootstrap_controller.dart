import 'dart:async';
import 'dart:io';
import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/widgets.dart';
import '../services/clerk_auth_service.dart';
import '../services/clerk_session_persistor.dart';
import 'app_deep_link_router.dart';
import '../services/app_log.dart';

typedef ClerkReachabilityProbe = Future<bool> Function();

/// Manages non-blocking Clerk initialization, reachability probing, and
/// exponential reconnect backoff so offline cold launches open immediately
/// into local data.
class AuthBootstrapController extends ChangeNotifier {
  AuthBootstrapController({
    ClerkAuthConfig? config,
    bool? isConfigured,
    ClerkReachabilityProbe? reachabilityProbe,
    List<Duration> backoffDelays = defaultBackoffDelays,
  })  : config = config,
        isConfigured = isConfigured ?? (config != null),
        _reachabilityProbe = reachabilityProbe ?? defaultReachabilityProbe,
        _backoffDelays = backoffDelays.isEmpty
            ? defaultBackoffDelays
            : List<Duration>.unmodifiable(backoffDelays);

  factory AuthBootstrapController.fromEnvironment({
    required Stream<Uri?> deepLinkStream,
    ClerkReachabilityProbe? reachabilityProbe,
    List<Duration> backoffDelays = defaultBackoffDelays,
  }) {
    final config = ClerkAuthService.isConfigured
        ? ClerkAuthConfig(
            publishableKey: ClerkAuthService.publishableKey,
            redirectionGenerator: defaultOAuthRedirect,
            deepLinkStream: deepLinkStream,
            // The session is written where the app's other data lives -
            // %APPDATA%\Saaty\Saaty on Windows - instead of the shared
            // Documents folder Clerk's default persistor picks, so an installer
            // and a portable zip keep the same session across restarts. On
            // Android that folder does not exist and cannot be created, which
            // is why the session never survived a restart there; the persistor
            // below resolves the platform's own support directory, creates it,
            // and reports a failed write instead of dropping it.
            persistor: SaatyClerkPersistor(
              onWriteFailed: (error, stack) =>
                  logError('clerkSessionPersist', error, stack),
            ),
          )
        : null;
    return AuthBootstrapController(
      config: config,
      isConfigured: config != null,
      reachabilityProbe: reachabilityProbe,
      backoffDelays: backoffDelays,
    );
  }

  static const List<Duration> defaultBackoffDelays = [
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 20),
    Duration(seconds: 40),
    Duration(seconds: 60),
  ];

  /// Strategies that leave the app to finish: OAuth of every flavour, an
  /// emailed sign-in link, and enterprise SSO.
  ///
  /// A null redirect for any of these is what makes Clerk fall back to a
  /// WebView on desktop, so the invariant this guards is "no WebView, ever".
  static bool isRedirectStrategy(clerk.Strategy strategy) =>
      strategy.isOauth || strategy.isEmailLink || strategy.isEnterpriseSSO;

  /// The redirect Clerk should send the browser back to, or null when the
  /// strategy finishes inside the app.
  static Uri? redirectFor(clerk.Strategy strategy) =>
      isRedirectStrategy(strategy)
          ? Uri.parse(AppDeepLinkRouter.oauthRedirectUri)
          : null;

  static Uri? defaultOAuthRedirect(
    BuildContext context,
    clerk.Strategy strategy,
  ) =>
      redirectFor(strategy);

  static Future<bool> defaultReachabilityProbe() async {
    final res = await InternetAddress.lookup('clerk.com')
        .timeout(const Duration(seconds: 2));
    return res.isNotEmpty && res.first.rawAddress.isNotEmpty;
  }

  final ClerkAuthConfig? config;
  final bool isConfigured;
  final ClerkReachabilityProbe _reachabilityProbe;
  final List<Duration> _backoffDelays;

  bool _isOnline = false;
  bool _isProbing = false;
  bool _disposed = false;
  int _backoffAttempt = 0;
  Timer? _retryTimer;

  bool get isOnline => _isOnline;

  bool get isProbing => _isProbing;

  int get backoffAttempt => _backoffAttempt;

  bool get hasPendingRetry => _retryTimer?.isActive ?? false;

  bool get shouldMountClerk => config != null && _isOnline;

  /// Triggers an immediate connectivity probe if not already online or probing.
  /// Never throws; schedules a reconnect backoff retry when offline.
  Future<bool> probeConnectivity() async {
    if (_disposed || !isConfigured || _isOnline) return _isOnline;
    if (_isProbing) return false;
    _retryTimer?.cancel();
    _retryTimer = null;
    _isProbing = true;
    try {
      final reachable = await _reachabilityProbe();
      if (_disposed) return false;
      if (reachable) {
        _isOnline = true;
        _backoffAttempt = 0;
        notifyListeners();
        return true;
      }
      _scheduleRetry();
      return false;
    } catch (_) {
      if (!_disposed) _scheduleRetry();
      return false;
    } finally {
      _isProbing = false;
    }
  }

  /// Convenience callback compatible with [ClerkAuthService.onRetryConnection].
  void retryNow() {
    unawaited(probeConnectivity());
  }

  void _scheduleRetry() {
    if (_disposed || !isConfigured || _isOnline) return;
    _retryTimer?.cancel();
    final idx = _backoffAttempt < _backoffDelays.length
        ? _backoffAttempt
        : _backoffDelays.length - 1;
    final delay = _backoffDelays[idx];
    _backoffAttempt++;
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      if (!_disposed && !_isOnline) {
        unawaited(probeConnectivity());
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    super.dispose();
  }
}
