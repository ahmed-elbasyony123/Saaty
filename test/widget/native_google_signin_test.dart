import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/clerk_auth_service.dart';
import 'package:saaty_journal/widgets/clerk_account_card.dart';

class _FakeGoogleIdTokenProvider extends GoogleIdTokenProvider {
  _FakeGoogleIdTokenProvider({this.result, this.error});

  final GoogleIdTokenResult? result;
  final Object? error;
  int requests = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<GoogleIdTokenResult?> requestIdToken() async {
    requests++;
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<void> signOut() async {}
}

class _FakeClerkSession extends ClerkSignInSession {
  _FakeClerkSession({
    this.supportsNative = true,
    this.supportsBrowser = false,
  });

  final bool supportsNative;
  final bool supportsBrowser;
  bool signedIn = false;
  GoogleIdTokenResult? receivedToken;
  int browserGoogleCalls = 0;

  @override
  bool get hasUser => signedIn;

  @override
  bool get supportsGoogleIdToken => supportsNative;

  @override
  bool get supportsGoogleOAuth => supportsBrowser;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> signInWithGoogleIdToken(GoogleIdTokenResult result) async {
    receivedToken = result;
    signedIn = true;
  }

  @override
  Future<void> signInWithGoogleBrowser(BuildContext context) async {
    browserGoogleCalls++;
    signedIn = true;
  }
}

void main() {
  Future<bool? Function()> mountLogin(
    WidgetTester tester, {
    required _FakeClerkSession session,
    required _FakeGoogleIdTokenProvider provider,
    bool? flagEnabled = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => ClerkLoginScreen(
                          sessionOverride: session,
                          googleIdTokenProviderOverride: provider,
                          nativeGoogleSignInEnabledOverride: flagEnabled,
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
    return () => result;
  }

  test('feature flag defaults to false until dashboard setup is confirmed', () {
    expect(ClerkAuthService.nativeGoogleSignInEnabled, isFalse);
  });

  test('splitDisplayName handles single, multi-word, and blank names', () {
    expect(GoogleIdTokenResult.splitDisplayName(null), (null, null));
    expect(GoogleIdTokenResult.splitDisplayName('   '), (null, null));
    expect(GoogleIdTokenResult.splitDisplayName('Ahmed'), ('Ahmed', null));
    expect(GoogleIdTokenResult.splitDisplayName('Ahmed El Basyony'), (
      'Ahmed',
      'El Basyony',
    ));
  });

  testWidgets('Google button hidden when neither native nor browser is enabled', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await mountLogin(
        tester,
        session: _FakeClerkSession(supportsNative: true, supportsBrowser: false),
        provider: _FakeGoogleIdTokenProvider(),
        flagEnabled: false,
      );
      expect(
        find.byKey(const Key('saaty-google-sign-in-button')),
        findsNothing,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('successful native Google sign-in passes token and pops true', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeClerkSession(
        supportsNative: true,
        supportsBrowser: true,
      );
      final provider = _FakeGoogleIdTokenProvider(
        result: const GoogleIdTokenResult(
          idToken: 'fake-google-id-token',
          firstName: 'Ahmed',
          lastName: 'Elbasyony',
        ),
      );
      final readPopped = await mountLogin(
        tester,
        session: session,
        provider: provider,
        flagEnabled: true,
      );

      expect(find.text('المتابعة بحساب Google'), findsOneWidget);
      await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(provider.requests, 1);
      expect(session.receivedToken?.idToken, 'fake-google-id-token');
      expect(session.receivedToken?.firstName, 'Ahmed');
      expect(session.browserGoogleCalls, 0);
      expect(readPopped(), isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('cancelled Google picker stays quiet without error or fallback', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeClerkSession(
        supportsNative: true,
        supportsBrowser: true,
      );
      final provider = _FakeGoogleIdTokenProvider(result: null);
      await mountLogin(
        tester,
        session: session,
        provider: provider,
        flagEnabled: true,
      );

      await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(provider.requests, 1);
      expect(session.receivedToken, isNull);
      expect(session.browserGoogleCalls, 0);
      expect(find.byKey(const Key('saaty-auth-error-banner')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'native Google error shows Arabic banner when browser OAuth disabled', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeClerkSession(
        supportsNative: true,
        supportsBrowser: false,
      );
      final provider = _FakeGoogleIdTokenProvider(error: 'ApiException: 10');
      await mountLogin(
        tester,
        session: session,
        provider: provider,
        flagEnabled: true,
      );

      await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(
        find.text('إعدادات تسجيل الدخول بحساب Google غير مكتملة على هذا الجهاز.'),
        findsOneWidget,
      );
      expect(find.textContaining('ApiException'), findsNothing);
      final banner = tester.getRect(
        find.byKey(const Key('saaty-auth-error-banner')),
      );
      final button = tester.getRect(
        find.byKey(const Key('saaty-google-sign-in-button')),
      );
      expect(banner.bottom, lessThanOrEqualTo(button.top));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'native Google error falls back automatically to browser OAuth when enabled',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeClerkSession(
        supportsNative: true,
        supportsBrowser: true,
      );
      final provider = _FakeGoogleIdTokenProvider(error: 'ApiException: 10');
      final readPopped = await mountLogin(
        tester,
        session: session,
        provider: provider,
        flagEnabled: true,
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
  });
}
