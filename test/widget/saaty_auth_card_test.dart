import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/clerk_account_card.dart';
import 'package:saaty_journal/widgets/saaty_auth_card.dart';

class _FakeGoogleIdTokenProvider extends GoogleIdTokenProvider {
  _FakeGoogleIdTokenProvider({this.configured = true, this.result, this.error});

  final bool configured;
  final GoogleIdTokenResult? result;
  final Object? error;
  int requests = 0;

  @override
  bool get isConfigured => configured;

  @override
  Future<GoogleIdTokenResult?> requestIdToken() async {
    requests++;
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<void> signOut() async {}
}

class _FakeAuthSession extends ClerkSignInSession {
  _FakeAuthSession({
    this.supportsNativeGoogle = true,
    this.supportsBrowserGoogle = true,
    this.supportsPassword = true,
    this.supportsReset = true,
  });

  final bool supportsNativeGoogle;
  final bool supportsBrowserGoogle;
  final bool supportsPassword;
  final bool supportsReset;

  bool signedIn = false;
  Object? errorToThrow;
  EmailSignUpStep nextSignUpStep = EmailSignUpStep.needsEmailVerification;

  String? lastSignInEmail;
  String? lastSignInPassword;
  String? lastSignUpEmail;
  String? lastSignUpPassword;
  String? lastVerifyCode;
  String? lastResetEmail;
  String? lastResetCode;
  String? lastResetNewPassword;
  GoogleIdTokenResult? lastGoogleToken;
  int browserGoogleCalls = 0;
  int resendCalls = 0;
  bool? lastResendWasReset;
  int resetFlowCalls = 0;

  @override
  bool get hasUser => signedIn;

  @override
  bool get supportsGoogleIdToken => supportsNativeGoogle;

  @override
  bool get supportsGoogleOAuth => supportsBrowserGoogle;

  @override
  bool get supportsPasswordAuth => supportsPassword;

  @override
  bool get supportsPasswordReset => supportsReset;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> resetAuthFlow() async {
    resetFlowCalls++;
  }

  @override
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastSignInEmail = email;
    lastSignInPassword = password;
    signedIn = true;
  }

  @override
  Future<EmailSignUpStep> signUpWithEmailPassword({
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastSignUpEmail = email;
    lastSignUpPassword = password;
    if (nextSignUpStep == EmailSignUpStep.signedIn) {
      signedIn = true;
    }
    return nextSignUpStep;
  }

  @override
  Future<void> verifySignUpEmailCode({required String code}) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastVerifyCode = code;
    signedIn = true;
  }

  @override
  Future<void> resendEmailCode({required bool isPasswordReset}) async {
    if (errorToThrow != null) throw errorToThrow!;
    resendCalls++;
    lastResendWasReset = isPasswordReset;
  }

  @override
  Future<void> startPasswordReset({required String email}) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastResetEmail = email;
  }

  @override
  Future<void> completePasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastResetEmail = email;
    lastResetCode = code;
    lastResetNewPassword = newPassword;
    signedIn = true;
  }

  @override
  Future<void> signInWithGoogleIdToken(GoogleIdTokenResult result) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastGoogleToken = result;
    signedIn = true;
  }

  @override
  Future<void> signInWithGoogleBrowser(BuildContext context) async {
    if (errorToThrow != null) throw errorToThrow!;
    browserGoogleCalls++;
    signedIn = true;
  }
}

void main() {
  Future<bool? Function()> pumpLoginRoute(
    WidgetTester tester, {
    required _FakeAuthSession session,
    _FakeGoogleIdTokenProvider? provider,
    bool? nativeFlag = true,
    Size size = const Size(1280, 800),
    Brightness brightness = Brightness.light,
    String accentKey = 'teal',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    bool? popped;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDesktopTheme(
          brightness: brightness,
          accent: SaatyAccents.resolve(accentKey, brightness),
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    popped = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => ClerkLoginScreen(
                          sessionOverride: session,
                          googleIdTokenProviderOverride: provider,
                          nativeGoogleSignInEnabledOverride: nativeFlag,
                        ),
                      ),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => popped;
  }

  testWidgets('sign-in with email and password completes login', (
    tester,
  ) async {
    final session = _FakeAuthSession();
    final readPopped = await pumpLoginRoute(tester, session: session);

    await tester.enterText(
      find.byKey(const Key('saaty-auth-email-field')),
      'ahmed@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('saaty-auth-password-field')),
      'StrongPass123!',
    );
    await tester.tap(find.byKey(const Key('saaty-auth-submit-button')));
    await tester.pumpAndSettle();

    expect(session.lastSignInEmail, 'ahmed@example.com');
    expect(session.lastSignInPassword, 'StrongPass123!');
    expect(readPopped(), isTrue);
  });

  testWidgets('sign-up transitions to email verification code and signs in', (
    tester,
  ) async {
    final session = _FakeAuthSession();
    final readPopped = await pumpLoginRoute(tester, session: session);

    await tester.tap(find.byKey(const Key('saaty-auth-to-signup-link')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('saaty-auth-email-field')),
      'newuser@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('saaty-auth-password-field')),
      'MySecret123!',
    );
    await tester.enterText(
      find.byKey(const Key('saaty-auth-confirm-password-field')),
      'MySecret123!',
    );
    await tester.tap(find.byKey(const Key('saaty-auth-submit-button')));
    await tester.pumpAndSettle();

    expect(session.lastSignUpEmail, 'newuser@example.com');
    expect(find.byKey(const Key('saaty-auth-code-field')), findsOneWidget);
    expect(find.text('تأكيد البريد الإلكتروني'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('saaty-auth-code-field')),
      '123456',
    );
    await tester.tap(find.byKey(const Key('saaty-auth-submit-button')));
    await tester.pumpAndSettle();

    expect(session.lastVerifyCode, '123456');
    expect(readPopped(), isTrue);
  });

  testWidgets('forgot password requests code, resets password, and signs in', (
    tester,
  ) async {
    final session = _FakeAuthSession();
    final readPopped = await pumpLoginRoute(tester, session: session);

    await tester.tap(find.byKey(const Key('saaty-auth-forgot-link')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('saaty-auth-email-field')),
      'reset@example.com',
    );
    await tester.tap(find.byKey(const Key('saaty-auth-submit-button')));
    await tester.pumpAndSettle();

    expect(session.lastResetEmail, 'reset@example.com');
    expect(find.text('تعيين كلمة مرور جديدة'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('saaty-auth-code-field')),
      '654321',
    );
    await tester.enterText(
      find.byKey(const Key('saaty-auth-password-field')),
      'NewPass123!',
    );
    await tester.enterText(
      find.byKey(const Key('saaty-auth-confirm-password-field')),
      'NewPass123!',
    );
    await tester.tap(find.byKey(const Key('saaty-auth-submit-button')));
    await tester.pumpAndSettle();

    expect(session.lastResetCode, '654321');
    expect(session.lastResetNewPassword, 'NewPass123!');
    expect(readPopped(), isTrue);
  });

  testWidgets('Google sign-in on Android uses native ID token provider', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeAuthSession();
      final provider = _FakeGoogleIdTokenProvider(
        result: const GoogleIdTokenResult(
          idToken: 'android-id-token',
          firstName: 'Ahmed',
        ),
      );
      final readPopped = await pumpLoginRoute(
        tester,
        session: session,
        provider: provider,
        nativeFlag: true,
        size: const Size(390, 844),
      );

      // Single Google entry point — no duplicate native button below the card.
      expect(find.text('المتابعة بحساب Google'), findsOneWidget);
      expect(
        find.byKey(const Key('native-google-sign-in-button')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(provider.requests, 1);
      expect(session.lastGoogleToken?.idToken, 'android-id-token');
      expect(session.browserGoogleCalls, 0);
      expect(readPopped(), isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Google sign-in on Windows uses browser OAuth', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final session = _FakeAuthSession();
      final provider = _FakeGoogleIdTokenProvider(
        result: const GoogleIdTokenResult(idToken: 'should-not-be-used'),
      );
      final readPopped = await pumpLoginRoute(
        tester,
        session: session,
        provider: provider,
        nativeFlag: true,
        size: const Size(1280, 800),
      );

      expect(find.text('المتابعة بحساب Google'), findsOneWidget);
      expect(find.text('أو بالبريد الإلكتروني'), findsOneWidget);

      await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(session.browserGoogleCalls, 1);
      expect(provider.requests, 0);
      expect(readPopped(), isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('cancelled native Google picker stays quiet with no error', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeAuthSession();
      final provider = _FakeGoogleIdTokenProvider(result: null);
      await pumpLoginRoute(
        tester,
        session: session,
        provider: provider,
        nativeFlag: true,
        size: const Size(390, 844),
      );

      await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('saaty-auth-error-banner')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('validation and server errors appear in Arabic copy only', (
    tester,
  ) async {
    final session = _FakeAuthSession();
    await pumpLoginRoute(tester, session: session);

    // Empty email validation
    await tester.tap(find.byKey(const Key('saaty-auth-submit-button')));
    await tester.pumpAndSettle();
    expect(find.text('أدخل بريدك الإلكتروني.'), findsOneWidget);

    // Clerk password incorrect error
    session.errorToThrow = const clerk.ClerkError(
      code: clerk.ClerkErrorCode.serverErrorResponse,
      message: 'form_password_incorrect (ERROR RECEIVED FROM SERVER)',
    );
    await tester.enterText(
      find.byKey(const Key('saaty-auth-email-field')),
      'ahmed@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('saaty-auth-password-field')),
      'wrongpass',
    );
    await tester.tap(find.byKey(const Key('saaty-auth-submit-button')));
    await tester.pumpAndSettle();

    expect(
      find.text('كلمة المرور غير صحيحة. حاول مرة أخرى.'),
      findsOneWidget,
    );
    expect(find.textContaining('form_password_incorrect'), findsNothing);
    expect(find.textContaining('ERROR RECEIVED FROM SERVER'), findsNothing);

    // Error banner must sit above the submit button (never overlap)
    final bannerRect = tester.getRect(
      find.byKey(const Key('saaty-auth-error-banner')),
    );
    final submitRect = tester.getRect(
      find.byKey(const Key('saaty-auth-submit-button')),
    );
    expect(bannerRect.bottom, lessThanOrEqualTo(submitRect.top));
  });

  test('mapSaatyAuthErrorToArabic never leaks raw English SDK strings', () {
    expect(
      mapSaatyAuthErrorToArabic('ApiException: 10'),
      'إعدادات تسجيل الدخول بحساب Google غير مكتملة على هذا الجهاز.',
    );
    expect(
      mapSaatyAuthErrorToArabic('SocketException: Failed host lookup'),
      'تعذّر الاتصال بالإنترنت. تحقق من الشبكة وحاول مرة أخرى.',
    );
    expect(
      mapSaatyAuthErrorToArabic('SIGN_IN_CANCELLED'),
      'تم إلغاء عملية تسجيل الدخول.',
    );
    final fallback = mapSaatyAuthErrorToArabic(
      Exception('weird internal flutter exception'),
    );
    expect(fallback, isNot(contains('weird')));
    expect(fallback, isNot(contains('exception')));
  });

  testWidgets('Android native Google error maps to Arabic with no raw text', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeAuthSession(supportsBrowserGoogle: false);
      final provider = _FakeGoogleIdTokenProvider(error: 'ApiException: 10');
      await pumpLoginRoute(
        tester,
        session: session,
        provider: provider,
        nativeFlag: true,
        size: const Size(390, 844),
      );

      await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(
        find.text('إعدادات تسجيل الدخول بحساب Google غير مكتملة على هذا الجهاز.'),
        findsOneWidget,
      );
      expect(find.textContaining('ApiException'), findsNothing);
      expect(session.browserGoogleCalls, 0);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
    'Android native Google failure automatically falls back to browser OAuth',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final session = _FakeAuthSession(
          supportsNativeGoogle: true,
          supportsBrowserGoogle: true,
        );
        final provider = _FakeGoogleIdTokenProvider(error: 'ApiException: 10');
        final readPopped = await pumpLoginRoute(
          tester,
          session: session,
          provider: provider,
          nativeFlag: true,
          size: const Size(390, 844),
        );

        await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
        await tester.pumpAndSettle();

        expect(provider.requests, 1);
        expect(session.browserGoogleCalls, 1);
        expect(find.byKey(const Key('saaty-auth-error-banner')), findsNothing);
        expect(readPopped(), isTrue);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Android native Google cancel does not fall back to browser OAuth',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final session = _FakeAuthSession(
          supportsNativeGoogle: true,
          supportsBrowserGoogle: true,
        );
        final provider = _FakeGoogleIdTokenProvider(result: null);
        await pumpLoginRoute(
          tester,
          session: session,
          provider: provider,
          nativeFlag: true,
          size: const Size(390, 844),
        );

        await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
        await tester.pumpAndSettle();

        expect(provider.requests, 1);
        expect(session.browserGoogleCalls, 0);
        expect(find.byKey(const Key('saaty-auth-error-banner')), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('Google button is hidden on Android when unconfigured', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await pumpLoginRoute(
        tester,
        session: _FakeAuthSession(
          supportsNativeGoogle: false,
          supportsBrowserGoogle: false,
        ),
        provider: _FakeGoogleIdTokenProvider(configured: false),
        nativeFlag: true,
        size: const Size(390, 844),
      );
      expect(find.byKey(const Key('saaty-google-sign-in-button')), findsNothing);
      expect(find.text('أو بالبريد الإلكتروني'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Google button is hidden on Windows when OAuth disabled', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpLoginRoute(
        tester,
        session: _FakeAuthSession(
          supportsBrowserGoogle: false,
          supportsPassword: true,
          supportsReset: false,
        ),
        size: const Size(1280, 800),
      );
      expect(find.byKey(const Key('saaty-google-sign-in-button')), findsNothing);
      expect(find.byKey(const Key('saaty-auth-forgot-link')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('password visibility toggle switches obscureText', (
    tester,
  ) async {
    await pumpLoginRoute(tester, session: _FakeAuthSession());

    final fieldBefore = tester.widget<TextField>(
      find.byKey(const Key('saaty-auth-password-field')),
    );
    expect(fieldBefore.obscureText, isTrue);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump();

    final fieldAfter = tester.widget<TextField>(
      find.byKey(const Key('saaty-auth-password-field')),
    );
    expect(fieldAfter.obscureText, isFalse);
  });

  test(
    'mapSaatyAuthErrorToArabic maps Clerk too-many-times rate limit copy',
    () {
      expect(
        mapSaatyAuthErrorToArabic(
          'You have tried too many times. Please try again later. '
          '(ERROR RECEIVED FROM SERVER)',
        ),
        'محاولات كثيرة متتالية. انتظر قليلاً ثم حاول مرة أخرى.',
      );
    },
  );

  testWidgets(
    'onBrowserOAuthStarted fires for Windows browser Google and not native Android Google',
    (tester) async {
      var startedCalls = 0;

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SaatyAuthCard(
                  session: _FakeAuthSession(supportsBrowserGoogle: true),
                  onBrowserOAuthStarted: () => startedCalls++,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
        await tester.pumpAndSettle();
        expect(startedCalls, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }

      startedCalls = 0;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SaatyAuthCard(
                  session: _FakeAuthSession(supportsNativeGoogle: true),
                  googleIdTokenProviderOverride: _FakeGoogleIdTokenProvider(
                    configured: true,
                    result: null,
                  ),
                  nativeGoogleSignInEnabledOverride: true,
                  onBrowserOAuthStarted: () => startedCalls++,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
        await tester.pumpAndSettle();
        expect(startedCalls, 0);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('legacy Clerk fallback link is completely removed', (
    tester,
  ) async {
    await pumpLoginRoute(tester, session: _FakeAuthSession());
    expect(find.byKey(const Key('saaty-auth-card')), findsOneWidget);
    expect(find.byKey(const Key('saaty-auth-clerk-fallback-link')), findsNothing);
    expect(find.text('استخدام واجهة Clerk البديلة'), findsNothing);
  });

  for (final size in const [
    Size(390, 844), // phone
    Size(768, 1024), // tablet
    Size(1280, 800), // laptop
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'renders cleanly at ${size.width.toInt()}x${size.height.toInt()} '
        '(${brightness.name}) without overflow',
        (tester) async {
          debugDefaultTargetPlatformOverride = size.width < 600
              ? TargetPlatform.android
              : TargetPlatform.windows;
          try {
            final session = _FakeAuthSession();
            final provider = _FakeGoogleIdTokenProvider();
            await pumpLoginRoute(
              tester,
              session: session,
              provider: provider,
              nativeFlag: true,
              size: size,
              brightness: brightness,
              accentKey: brightness == Brightness.dark ? 'indigo' : 'ocean',
            );

            expect(tester.takeException(), isNull);
            final cardSize = tester.getSize(
              find.byKey(const Key('saaty-auth-card')),
            );
            expect(cardSize.width, lessThanOrEqualTo(440));
            expect(cardSize.width, greaterThan(280));
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        },
      );
    }
  }
}
