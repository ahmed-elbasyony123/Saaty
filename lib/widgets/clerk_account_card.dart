import 'dart:async';
import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import '../app/external_browser_flow.dart';
import '../platform/platform.dart';
import '../services/clerk_auth_service.dart';
import '../services/sign_out_policy.dart';
import '../theme/desktop_tokens.dart';
import 'saaty_auth_card.dart';

/// Login card shown in Settings/Onboarding when sign-in is configured.
class ClerkAccountCard extends StatelessWidget {
  final VoidCallback? onSignedIn;

  /// What a sign-out would discard, asked before the session ends: signing out
  /// now also isolates the device from the account that leaves (#35).
  final Future<SignOutPlan> Function()? signOutPlan;

  const ClerkAccountCard({super.key, this.onSignedIn, this.signOutPlan});

  /// Warns about unsynced work before a sign-out, and lets the user back out.
  Future<bool> _confirmSignOut(BuildContext context) async {
    final plan = signOutPlan == null ? null : await signOutPlan!();
    if (!context.mounted) return false;
    if (plan == null || !plan.needsWarning) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: Text(
          '${plan.warningMessage}\n\n'
          'بعد تسجيل الخروج هتتمسح بيانات الحساب من الجهاز، '
          'والحساب التاني مش هيشوف حاجة منها.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('تسجيل الخروج ومسح الجهاز'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _openLogin(BuildContext context) async {
    final ok = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const ClerkLoginScreen()));
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF0F766E),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(
            top: 24,
            bottom: 24,
            left: 16,
            right: 16,
          ),
          duration: const Duration(seconds: 2),
          content: const Text(
            'تم تسجيل الدخول بنجاح ✅',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      );
      onSignedIn?.call();
    }
  }

  static String _userLabel(dynamic user) {
    try {
      final email = user.email;
      if (email is String && email.trim().isNotEmpty) return email.trim();
    } catch (_) {}
    try {
      final primary = user.primaryEmailAddress;
      if (primary is String && primary.trim().isNotEmpty) return primary.trim();
      if (primary != null) {
        final addr = (primary as dynamic).emailAddress;
        if (addr is String && addr.trim().isNotEmpty) return addr.trim();
      }
    } catch (_) {}
    try {
      final name = user.name;
      if (name is String && name.trim().isNotEmpty) return name.trim();
    } catch (_) {}
    try {
      final first = user.firstName;
      if (first is String && first.trim().isNotEmpty) return first.trim();
    } catch (_) {}
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final auth = ClerkAuthService.maybeOf(context);
    if (auth == null) {
      return Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: cs.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'تسجيل الدخول',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(
                'التطبيق يعمل حالياً بدون إنترنت. اتصل بالإنترنت لتسجيل الدخول ومزامنة يومياتك.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    ClerkAuthService.instance.onRetryConnection?.call();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('جاري التحقق من الاتصال بالإنترنت...'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  icon: const Icon(Icons.wifi_find_rounded),
                  label: const Text('إعادة المحاولة عند توفر الإنترنت'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final user = auth.user;
        final label = user == null ? '' : _userLabel(user);

        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تسجيل الدخول',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text(
                  user != null
                      ? 'أنت مسجّل الدخول.${label.isNotEmpty ? '\n$label' : ''}'
                      : 'سجّل الدخول أو أنشئ حساباً لمزامنة يومياتك باسم حسابك.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: user != null
                      ? OutlinedButton.icon(
                          onPressed: () async {
                            if (!await _confirmSignOut(context)) return;
                            await auth.signOut();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم تسجيل الخروج'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.logout),
                          label: const Text('تسجيل الخروج'),
                        )
                      : FilledButton.icon(
                          onPressed: () => _openLogin(context),
                          icon: const Icon(Icons.login),
                          label: const Text('تسجيل الدخول / إنشاء حساب'),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Outcome of starting an email/password sign-up.
enum EmailSignUpStep {
  /// The user is already signed in.
  signedIn,

  /// Clerk created the sign-up and prepared an email verification code.
  needsEmailVerification,
}

/// Structured error codes produced by Saaty's session wrapper so UI code can
/// map them cleanly into Arabic copy.
enum SaatyAuthErrorCode {
  cancelled,
  secondFactorRequired,
  clientTrustRequired,
  missingRequiredFields,
  passwordResetNotStarted,
  googleSignInIncomplete,
  unsupported,
}

class SaatyAuthException implements Exception {
  const SaatyAuthException(this.code);

  final SaatyAuthErrorCode code;

  @override
  String toString() => 'SaatyAuthException($code)';
}

/// Sign-in page. Confirms the session as soon as the app returns from the
/// browser OAuth flow, then closes automatically when the user is signed in.
/// The part of the Clerk session this screen needs, so the resume gate and
/// Arabic sign-in card can be exercised without a live Clerk instance.
/// `ClerkAuthState` comes from the clerk_flutter package and cannot be
/// constructed in a test.
abstract class ClerkSignInSession {
  bool get hasUser;

  /// True when Clerk failed to fetch its environment (`env.isEmpty`), which
  /// otherwise makes `ClerkAuthentication` render an empty white widget.
  bool get isUnavailable => false;

  /// True only while a sign-in or sign-up attempt is actively in flight (for
  /// example after the user tapped an OAuth button that opened the browser).
  /// Leaving the foreground with nothing in flight — locking the screen or
  /// pulling down the notification shade — must never start confirmation.
  bool get hasPendingAuthFlow => false;

  /// True when the active Clerk instance exposes `Strategy.oauthTokenGoogle`
  /// (`google_one_tap`) as an allowed first factor.
  bool get supportsGoogleIdToken => false;

  /// True when the active Clerk instance allows browser Google OAuth.
  bool get supportsGoogleOAuth => true;

  /// True when Clerk supports password-based email sign-in / sign-up.
  bool get supportsPasswordAuth => true;

  /// True when Clerk supports email-code password reset.
  bool get supportsPasswordReset => true;

  /// Fallback minimum password length when [passwordSettings] is unavailable.
  int get minPasswordLength => 8;

  /// Active password rules from Clerk's environment, if available.
  clerk.PasswordSettings? get passwordSettings => null;

  Future<void> refresh();

  /// Retries loading the Clerk environment after an initial failure.
  Future<void> retryInitialization() async {}

  /// Clears any in-progress sign-in or sign-up state on the Clerk client.
  Future<void> resetAuthFlow() async {}

  /// Exchanges a native Google ID token for a Clerk session (signing up if
  /// the account does not exist yet).
  Future<void> signInWithGoogleIdToken(GoogleIdTokenResult result) async {
    throw UnsupportedError('Google ID token sign-in is not supported.');
  }

  /// Starts browser-based Google OAuth (used on Windows).
  Future<void> signInWithGoogleBrowser(BuildContext context) async {
    throw const SaatyAuthException(SaatyAuthErrorCode.unsupported);
  }

  /// Signs in with email and password.
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    throw const SaatyAuthException(SaatyAuthErrorCode.unsupported);
  }

  /// Creates an account with email and password and triggers email
  /// verification when Clerk requires it.
  Future<EmailSignUpStep> signUpWithEmailPassword({
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    throw const SaatyAuthException(SaatyAuthErrorCode.unsupported);
  }

  /// Submits the 6-digit email verification code for the active sign-up.
  Future<void> verifySignUpEmailCode({required String code}) async {
    throw const SaatyAuthException(SaatyAuthErrorCode.unsupported);
  }

  /// Resends the active verification code for sign-up or password reset.
  Future<void> resendEmailCode({required bool isPasswordReset}) async {
    throw const SaatyAuthException(SaatyAuthErrorCode.unsupported);
  }

  /// Starts an email-code password reset flow.
  Future<void> startPasswordReset({required String email}) async {
    throw const SaatyAuthException(SaatyAuthErrorCode.unsupported);
  }

  /// Completes password reset with the emailed 6-digit [code] and
  /// [newPassword].
  Future<void> completePasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    throw const SaatyAuthException(SaatyAuthErrorCode.unsupported);
  }
}

class _ClerkSignInSession implements ClerkSignInSession {
  _ClerkSignInSession(this._auth);

  final ClerkAuthState _auth;

  @override
  bool get hasUser => _auth.user != null;

  @override
  bool get isUnavailable => _auth.isNotAvailable;

  @override
  bool get hasPendingAuthFlow => _auth.isSigningIn || _auth.isSigningUp;

  @override
  bool get supportsGoogleIdToken =>
      _auth.env.config.firstFactors.contains(clerk.Strategy.oauthTokenGoogle);

  @override
  bool get supportsGoogleOAuth =>
      _auth.env.oauthStrategies.contains(clerk.Strategy.oauthGoogle);

  @override
  bool get supportsPasswordAuth => _auth.env.hasPasswordStrategy;

  @override
  bool get supportsPasswordReset => _auth.env.config.firstFactors.contains(
    clerk.Strategy.resetPasswordEmailCode,
  );

  @override
  int get minPasswordLength => _auth.env.user.passwordSettings.minLength > 0
      ? _auth.env.user.passwordSettings.minLength
      : 8;

  @override
  clerk.PasswordSettings? get passwordSettings =>
      _auth.env.isEmpty ? null : _auth.env.user.passwordSettings;

  @override
  Future<void> refresh() => _auth.refreshClient();

  @override
  Future<void> retryInitialization() async {
    await _auth.refreshEnvironment();
    if (!_auth.isNotAvailable) {
      await _auth.refreshClient();
    }
  }

  @override
  Future<void> resetAuthFlow() => _captureClerkError(() => _auth.resetClient());

  /// Captures errors emitted on `ClerkAuthState.errorStream` (which happens
  /// whenever any listener is attached) and rethrows them so `SaatyAuthCard`
  /// always receives errors as exceptions to map into Arabic copy.
  Future<T> _captureClerkError<T>(Future<T> Function() action) async {
    clerk.ClerkError? captured;
    final sub = _auth.errorStream.listen((err) {
      captured ??= err;
    });
    try {
      final result = await action();
      // Give broadcast errorStream listeners one microtask turn to deliver
      // asynchronous errors before deciding the call succeeded.
      await Future<void>.delayed(Duration.zero);
      if (captured != null) throw captured!;
      return result;
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<void> signInWithGoogleIdToken(GoogleIdTokenResult result) async {
    await _captureClerkError(() async {
      // Clear any stale incomplete sign-in/sign-up left behind by an earlier
      // attempt so it neither blocks idTokenSignUp nor leaves pendingAuth true.
      if (_auth.signIn != null || _auth.signUp != null) {
        await _auth.resetClient();
      }
      await _auth.idTokenSignIn(
        provider: clerk.IdTokenProvider.google,
        token: result.idToken,
      );
      if (_auth.user != null) return;
      if (_auth.signIn?.isTransferable == true ||
          _auth.signUp?.isTransferable == true) {
        await _auth.transfer();
        if (_auth.user != null) return;
      }
      if (_auth.signIn?.needsSecondFactor == true) {
        throw const SaatyAuthException(SaatyAuthErrorCode.secondFactorRequired);
      }
      if (_auth.signIn?.needsClientTrust == true) {
        throw const SaatyAuthException(SaatyAuthErrorCode.clientTrustRequired);
      }
      if (_auth.signIn == null && _auth.signUp == null) {
        await _auth.idTokenSignUp(
          provider: clerk.IdTokenProvider.google,
          idToken: result.idToken,
          firstName: result.firstName,
          lastName: result.lastName,
        );
        if (_auth.user == null && _auth.signUp?.isTransferable == true) {
          await _auth.transfer();
        }
      }
    });
  }

  @override
  Future<void> signInWithGoogleBrowser(BuildContext context) async {
    clerk.ClerkError? captured;
    await _auth.ssoSignIn(
      context,
      clerk.Strategy.oauthGoogle,
      onError: (err) => captured = err,
    );
    if (captured != null) throw captured!;
  }

  @override
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    await _captureClerkError(() async {
      if (_auth.signIn != null && _auth.signIn!.identifier != email) {
        await _auth.resetClient();
      }
      await _auth.attemptSignIn(
        strategy: clerk.Strategy.password,
        identifier: email,
        password: password,
      );
      if (_auth.user != null) return;
      if (_auth.signIn?.isTransferable == true) {
        await _auth.transfer();
        if (_auth.user != null) return;
      }
      if (_auth.signIn?.needsSecondFactor == true) {
        throw const SaatyAuthException(SaatyAuthErrorCode.secondFactorRequired);
      }
      if (_auth.signIn?.needsClientTrust == true) {
        throw const SaatyAuthException(SaatyAuthErrorCode.clientTrustRequired);
      }
    });
  }

  @override
  Future<EmailSignUpStep> signUpWithEmailPassword({
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    return _captureClerkError(() async {
      if (_auth.signUp != null && _auth.signUp!.emailAddress != email) {
        await _auth.resetClient();
      }
      await _auth.attemptSignUp(
        strategy: clerk.Strategy.password,
        emailAddress: email,
        password: password,
        passwordConfirmation: passwordConfirmation,
      );
      if (_auth.user != null) return EmailSignUpStep.signedIn;
      final signUp = _auth.signUp;
      if (signUp != null && signUp.isTransferable) {
        await _auth.transfer();
        if (_auth.user != null) return EmailSignUpStep.signedIn;
      }
      if (signUp == null) {
        throw const SaatyAuthException(
          SaatyAuthErrorCode.missingRequiredFields,
        );
      }
      if (signUp.missingFields.isNotEmpty) {
        throw const SaatyAuthException(
          SaatyAuthErrorCode.missingRequiredFields,
        );
      }
      if (signUp.unverified(clerk.Field.emailAddress)) {
        await _auth.attemptSignUp(strategy: clerk.Strategy.emailCode);
        if (_auth.user != null) return EmailSignUpStep.signedIn;
        if (_auth.signUp?.isVerifying(clerk.Strategy.emailCode) != true) {
          throw const SaatyAuthException(
            SaatyAuthErrorCode.passwordResetNotStarted,
          );
        }
        return EmailSignUpStep.needsEmailVerification;
      }
      if (signUp.isVerifying(clerk.Strategy.emailCode)) {
        return EmailSignUpStep.needsEmailVerification;
      }
      throw const SaatyAuthException(SaatyAuthErrorCode.missingRequiredFields);
    });
  }

  @override
  Future<void> verifySignUpEmailCode({required String code}) async {
    await _captureClerkError(() async {
      await _auth.attemptSignUp(
        strategy: clerk.Strategy.emailCode,
        code: code,
      );
      if (_auth.user == null && _auth.signUp?.isTransferable == true) {
        await _auth.transfer();
      }
    });
  }

  @override
  Future<void> resendEmailCode({required bool isPasswordReset}) async {
    await _captureClerkError(() async {
      await _auth.resendCode(
        isPasswordReset
            ? clerk.Strategy.resetPasswordEmailCode
            : clerk.Strategy.emailCode,
      );
    });
  }

  @override
  Future<void> startPasswordReset({required String email}) async {
    await _captureClerkError(() async {
      await _auth.resetClient();
      await _auth.initiatePasswordReset(
        identifier: email,
        strategy: clerk.Strategy.resetPasswordEmailCode,
      );
      if (_auth.signIn?.status != clerk.Status.needsFirstFactor) {
        throw const SaatyAuthException(
          SaatyAuthErrorCode.passwordResetNotStarted,
        );
      }
    });
  }

  @override
  Future<void> completePasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _captureClerkError(() async {
      await _auth.attemptSignIn(
        strategy: clerk.Strategy.resetPasswordEmailCode,
        identifier: email,
        password: newPassword,
        code: code,
      );
      if (_auth.user == null && _auth.signIn?.isTransferable == true) {
        await _auth.transfer();
      }
    });
  }
}

class ClerkLoginScreen extends StatefulWidget {
  const ClerkLoginScreen({
    super.key,
    this.sessionOverride,
    this.authContentOverride,
    this.googleIdTokenProviderOverride,
    this.nativeGoogleSignInEnabledOverride,
    this.showFallbackInitially = false,
  });

  /// Test seams. The Clerk component needs a live Clerk instance to build and
  /// `ClerkAuthState` cannot be made in a test, so both are injectable here.
  /// Production passes neither.
  final ClerkSignInSession? sessionOverride;

  /// Optional override rendered inside the Clerk fallback view (reached via
  /// the subtle toggle link below Saaty's Arabic card, or directly when
  /// [showFallbackInitially] is true).
  final Widget? authContentOverride;
  final GoogleIdTokenProvider? googleIdTokenProviderOverride;
  final bool? nativeGoogleSignInEnabledOverride;
  final bool showFallbackInitially;

  @override
  State<ClerkLoginScreen> createState() => _ClerkLoginScreenState();
}

class _ClerkLoginScreenState extends State<ClerkLoginScreen>
    with WidgetsBindingObserver {
  ClerkAuthState? _auth;
  ClerkSignInSession? _session;
  bool _confirming = false;
  bool _googleBusy = false;
  bool _retryingInit = false;
  bool _wasUnavailable = false;
  bool _finished = false;
  late bool _useClerkFallback;

  /// Whether the app actually left the foreground. A resume is only a return
  /// from the browser if it followed one; without this the first resume after
  /// the screen opens (on Windows the window coming up and taking focus) was
  /// read as a browser hand-off, and the screen opened into a confirmation
  /// spinner nobody asked for.
  bool _sawBackground = false;

  /// True only after [SaatyAuthCard] launches an external browser OAuth flow.
  /// Native Google account picker and email/password forms never set this, so
  /// a stale Clerk sign-in in memory cannot trigger a false confirming spinner.
  bool _expectingBrowserReturn = false;
  final ExternalBrowserFlow _flow = ExternalBrowserFlow();
  Timer? _resumeDelayTimer;
  Timer? _retryTimer;
  String? _lastError;

  /// On Android, the OS delivers `saaty://oauth-callback?rotating_token_nonce=...`
  /// directly to `ClerkAuth.parseDeepLink`. Calling `refreshClient()` 400 ms
  /// after resume races the in-flight nonce consumption and can wipe the sign-in.
  /// Give the deep link a real head start before falling back to polling.
  Duration get _resumeRefreshDelay =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const Duration(milliseconds: 3500)
      : const Duration(milliseconds: 400);

  @override
  void initState() {
    super.initState();
    _useClerkFallback = widget.showFallbackInitially;
    WidgetsBinding.instance.addObserver(this);
    // No `_flow.begin()` here on purpose: on mount nobody has been sent to the
    // browser, so claiming a hand-off is in flight is what made this screen
    // open into "جاري تأكيد تسجيل الدخول" with nothing to confirm. The flow
    // starts when the app actually leaves the foreground, below.
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = ClerkAuthService.maybeOf(context);
    if (!identical(auth, _auth)) {
      _auth?.removeListener(_handleAuthChanged);
      _auth = auth;
      _auth?.addListener(_handleAuthChanged);
    }
    _session =
        widget.sessionOverride ??
        (auth == null ? null : _ClerkSignInSession(auth));
    _wasUnavailable = _session?.isUnavailable == true;
    if (auth?.user != null && !_finished) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleAuthChanged();
      });
    }
  }

  void _handleAuthChanged() {
    if (!mounted || _finished) return;
    if (_auth?.user != null) {
      _completeLogin();
      return;
    }
    final unavailable = _session?.isUnavailable == true;
    if (unavailable != _wasUnavailable) {
      setState(() {
        _wasUnavailable = unavailable;
        if (!unavailable) _lastError = null;
      });
    }
  }

  void _completeLogin() {
    if (_finished || !mounted) return;
    _finished = true;
    _expectingBrowserReturn = false;
    _resumeDelayTimer?.cancel();
    _retryTimer?.cancel();
    Navigator.of(context).pop(true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final session = _session;
    final browserOAuthPending =
        _expectingBrowserReturn ||
        (_useClerkFallback &&
            !_googleBusy &&
            session != null &&
            session.hasPendingAuthFlow);
    if (state != AppLifecycleState.resumed) {
      // Leaving the foreground only counts as a browser hand-off when an
      // external browser OAuth flow is actually in flight. Opening the native
      // Google sheet, locking the screen, pulling down the notification shade,
      // or switching apps with a stale Clerk sign-in must not spin
      // "جاري تأكيد تسجيل الدخول..." on return.
      if (!browserOAuthPending) return;
      _sawBackground = true;
      _resumeDelayTimer?.cancel();
      _retryTimer?.cancel();
      _flow.begin();
      return;
    }
    // A resume with no background before it is the window regaining focus, not
    // a return from the browser. Touching the session there races the rotating
    // token into a silent sign-out.
    if (!_sawBackground) return;
    _sawBackground = false;
    final shouldConfirm = browserOAuthPending;
    _expectingBrowserReturn = false;
    if (!shouldConfirm || !_flow.shouldRefreshOnResume) {
      return;
    }
    _resumeDelayTimer?.cancel();
    _resumeDelayTimer = Timer(_resumeRefreshDelay, () {
      if (mounted && !_finished) _confirmLogin();
    });
  }

  Future<void> _confirmLogin() async {
    final session = _session;
    if (session == null || _finished || _confirming) return;
    if (session.hasUser) {
      _flow.succeed();
      _completeLogin();
      return;
    }
    setState(() {
      _confirming = true;
      _lastError = null;
    });
    await _tryRefresh();
  }

  Future<void> _tryRefresh() async {
    final session = _session;
    if (session == null || _finished || !mounted) return;
    try {
      await session.refresh();
    } catch (e) {
      _lastError = '$e';
    }
    if (!mounted || _finished) return;
    if (session.hasUser) {
      _flow.succeed();
      _completeLogin();
      return;
    }
    if (_flow.registerAttempt()) {
      _retryTimer = Timer(const Duration(seconds: 1), _tryRefresh);
    } else if (mounted) {
      // Out of attempts: stop spinning and hand control back to the user.
      setState(() {
        _confirming = false;
        _lastError ??=
            'لم يكتمل تسجيل الدخول بعد العودة من المتصفح. حاول مرة أخرى.';
      });
    }
  }

  GoogleIdTokenProvider get _googleIdTokenProvider =>
      widget.googleIdTokenProviderOverride ??
      AppDependencies.current.googleIdToken;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _showNativeGoogleButton {
    final flagEnabled =
        widget.nativeGoogleSignInEnabledOverride ??
        ClerkAuthService.nativeGoogleSignInEnabled;
    if (!flagEnabled || !_isAndroid) return false;
    final session = _session;
    if (session == null ||
        session.isUnavailable ||
        !session.supportsGoogleIdToken) {
      return false;
    }
    return _googleIdTokenProvider.isConfigured;
  }

  Future<void> _retryUnavailableInit() async {
    final session = _session;
    if (session == null || _retryingInit || _finished) return;
    setState(() {
      _retryingInit = true;
      _lastError = null;
    });
    try {
      await session.retryInitialization();
      if (mounted && session.isUnavailable) {
        setState(() {
          _lastError =
              'لسه مش قادر يوصل لخدمة تسجيل الدخول. تأكد من الإنترنت أو DNS وحاول تاني.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _lastError = 'تعذّر إعادة الاتصال بخدمة الدخول: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _retryingInit = false;
          _wasUnavailable = session.isUnavailable;
        });
      }
    }
  }

  Widget _buildUnavailableCard(BuildContext context, SaatyPalette palette) {
    final brightness = Theme.of(context).brightness;
    final errorColor = brightness == Brightness.dark
        ? const Color(0xFFF87171)
        : const Color(0xFFDC2626);
    return Container(
      key: const Key('clerk-unavailable-card'),
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
        border: Border.all(color: palette.border, width: SaatyShape.hairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.cloud_off_rounded, size: 36, color: errorColor),
          const SizedBox(height: 12),
          Text(
            'تعذّر الاتصال بخدمة تسجيل الدخول',
            textAlign: TextAlign.center,
            style: SaatyType.headingStyle(palette.inkPrimary, size: 17),
          ),
          const SizedBox(height: 8),
          Text(
            'تأكد من اتصال الإنترنت أو من إعدادات الـ DNS ثم اضغط إعادة المحاولة.',
            textAlign: TextAlign.center,
            style: SaatyType.bodyStyle(palette.inkTertiary, size: 13),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('clerk-unavailable-retry'),
            onPressed: _retryingInit ? null : _retryUnavailableInit,
            style: FilledButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: palette.accentOn,
              minimumSize: const Size.fromHeight(46),
            ),
            icon: _retryingInit
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.accentOn,
                    ),
                  )
                : const Icon(Icons.refresh_rounded),
            label: Text(_retryingInit ? 'جاري المحاولة...' : 'إعادة المحاولة'),
          ),
        ],
      ),
    );
  }

  Widget _buildCancelledBanner(SaatyPalette palette) {
    return Container(
      key: const Key('clerk-cancelled-banner'),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: palette.sidebar,
        borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
        border: Border.all(color: palette.border, width: SaatyShape.hairline),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'تم إلغاء انتظار تسجيل الدخول من المتصفح.',
              style: SaatyType.bodyStyle(palette.inkSecondary, size: 12.5),
            ),
          ),
          TextButton(
            onPressed: () => setState(_flow.retry),
            child: Text(
              'إعادة المحاولة',
              style: SaatyType.labelStyle(palette.accentText, size: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFallbackBody(BuildContext context, SaatyPalette palette) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_flow.isCancelled)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _buildCancelledBanner(palette),
          ),
        if (_lastError != null && !_confirming)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Card(
              key: const Key('clerk-error-banner'),
              margin: EdgeInsets.zero,
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _lastError!,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () => setState(() => _lastError = null),
                    ),
                  ],
                ),
              ),
            ),
          ),
        widget.authContentOverride ??
            ClerkErrorListener(child: ClerkAuthentication()),
        if (_showNativeGoogleButton) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(child: Divider()),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('أو'),
                ),
                Expanded(child: Divider()),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: OutlinedButton.icon(
              key: const Key('native-google-sign-in-button'),
              onPressed: _googleBusy ? null : _signInWithNativeGoogle,
              icon: _googleBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.account_circle_outlined),
              label: const Text('المتابعة بحساب Google'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ),
        ],
        if (_session != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Center(
              child: TextButton(
                key: const Key('saaty-auth-return-link'),
                onPressed: () => setState(() {
                  _lastError = null;
                  _expectingBrowserReturn = false;
                  _useClerkFallback = false;
                }),
                child: Text(
                  'العودة إلى واجهة ساعتي',
                  style: SaatyType.bodyStyle(palette.inkTertiary, size: 12.5),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _signInWithNativeGoogle() async {
    final session = _session;
    if (session == null || _googleBusy || _finished) return;
    setState(() {
      _googleBusy = true;
      _lastError = null;
    });
    try {
      final result = await _googleIdTokenProvider.requestIdToken();
      if (!mounted || _finished) return;
      if (result == null) {
        // User dismissed the account picker — stay quiet.
        return;
      }
      await session.signInWithGoogleIdToken(result);
      if (!mounted || _finished) return;
      if (session.hasUser) {
        _flow.succeed();
        _completeLogin();
        return;
      }
      setState(() {
        _lastError =
            'لم يكتمل تسجيل الدخول بحساب Google. جرّب مرة أخرى أو استخدم البريد الإلكتروني.';
      });
    } catch (e) {
      if (!mounted || _finished) return;
      setState(() {
        _lastError = mapSaatyAuthErrorToArabic(e);
      });
    } finally {
      if (mounted) {
        setState(() => _googleBusy = false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.removeListener(_handleAuthChanged);
    _resumeDelayTimer?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = resolveSaatyAuthPalette(context);
    final session = _session;
    final showUnavailable = session?.isUnavailable == true;
    final showSaatyCard = !showUnavailable && !_useClerkFallback && session != null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          title: Text(
            'تسجيل الدخول',
            style: SaatyType.headingStyle(palette.inkPrimary, size: 17),
          ),
          backgroundColor: palette.canvas,
          foregroundColor: palette.inkPrimary,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        body: SafeArea(
          child: Stack(
            children: [
              // Bounded and centred: a non-positioned Stack child takes the whole
              // window, so at 1280 the Clerk card stretched into a full-width bar.
              // A narrow window still gets the full width, because the constraint
              // is a maximum, not a fixed size.
              Positioned.fill(
                child: Center(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: showUnavailable
                        ? ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: _buildUnavailableCard(context, palette),
                          )
                        : showSaatyCard
                        ? ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 472),
                            child: SaatyAuthCard(
                              session: session,
                              onSignedIn: () {
                                _flow.succeed();
                                _completeLogin();
                              },
                              googleIdTokenProviderOverride:
                                  widget.googleIdTokenProviderOverride,
                              nativeGoogleSignInEnabledOverride:
                                  widget.nativeGoogleSignInEnabledOverride,
                              externalBanner: _flow.isCancelled
                                  ? _buildCancelledBanner(palette)
                                  : null,
                              onBrowserOAuthStarted: () =>
                                  _expectingBrowserReturn = true,
                              onUseClerkFallback: () => setState(() {
                                _lastError = null;
                                _expectingBrowserReturn = false;
                                _useClerkFallback = true;
                              }),
                            ),
                          )
                        : ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: _buildFallbackBody(context, palette),
                          ),
                  ),
                ),
              ),
              if (_confirming)
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.42),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 20,
                        ),
                        decoration: BoxDecoration(
                          color: palette.card,
                          borderRadius: BorderRadius.circular(
                            SaatyShape.cardRadius,
                          ),
                          border: Border.all(
                            color: palette.border,
                            width: SaatyShape.hairline,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(color: palette.accent),
                            const SizedBox(height: 12),
                            Text(
                              'جاري تأكيد تسجيل الدخول...',
                              style: SaatyType.labelStyle(
                                palette.inkPrimary,
                                size: 14,
                              ),
                            ),
                            const SizedBox(height: 8),
                            // A dismissed browser prompt must never leave the
                            // user stuck behind a spinner.
                            TextButton(
                              onPressed: () {
                                _retryTimer?.cancel();
                                setState(() {
                                  _flow.cancel();
                                  _expectingBrowserReturn = false;
                                  _confirming = false;
                                });
                              },
                              child: const Text('إلغاء'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
