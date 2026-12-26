import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/clerk_auth_service.dart';
import 'package:saaty_journal/widgets/clerk_account_card.dart';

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

class _FakeClerkSession extends ClerkSignInSession {
  _FakeClerkSession({this.supportsNative = true});

  final bool supportsNative;
  bool signedIn = false;
  GoogleIdTokenResult? receivedToken;

  @override
  bool get hasUser => signedIn;

  @override
  bool get supportsGoogleIdToken => supportsNative;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> signInWithGoogleIdToken(GoogleIdTokenResult result) async {
    receivedToken = result;
    signedIn = true;
  }
}

void main() {
  Future<bool?> pumpLogin(
    WidgetTester tester, {
    required _FakeClerkSession session,
    required _FakeGoogleIdTokenProvider provider,
    bool? flagEnabled = true,
  }) async {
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
                          authContentOverride: const Text(
                            'email-password-form',
                          ),
                          showFallbackInitially: true,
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
    return result;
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

  testWidgets('button is hidden when feature flag is off on Android', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await pumpLogin(
        tester,
        session: _FakeClerkSession(),
        provider: _FakeGoogleIdTokenProvider(),
        flagEnabled: false,
      );
      expect(
        find.byKey(const Key('native-google-sign-in-button')),
        findsNothing,
      );
      expect(find.text('email-password-form'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('button is hidden on Windows even when flag is enabled', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpLogin(
        tester,
        session: _FakeClerkSession(),
        provider: _FakeGoogleIdTokenProvider(),
        flagEnabled: true,
      );
      expect(
        find.byKey(const Key('native-google-sign-in-button')),
        findsNothing,
      );
      expect(find.text('email-password-form'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('button is hidden when Clerk lacks google_one_tap factor', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await pumpLogin(
        tester,
        session: _FakeClerkSession(supportsNative: false),
        provider: _FakeGoogleIdTokenProvider(),
        flagEnabled: true,
      );
      expect(
        find.byKey(const Key('native-google-sign-in-button')),
        findsNothing,
      );
      expect(find.text('email-password-form'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('button is hidden when GOOGLE_SERVER_CLIENT_ID is missing', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await pumpLogin(
        tester,
        session: _FakeClerkSession(),
        provider: _FakeGoogleIdTokenProvider(configured: false),
        flagEnabled: true,
      );
      expect(
        find.byKey(const Key('native-google-sign-in-button')),
        findsNothing,
      );
      expect(find.text('email-password-form'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('successful native Google sign-in passes token and pops true', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeClerkSession();
      final provider = _FakeGoogleIdTokenProvider(
        result: const GoogleIdTokenResult(
          idToken: 'fake-google-id-token',
          firstName: 'Ahmed',
          lastName: 'Elbasyony',
        ),
      );
      bool? poppedResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      poppedResult = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => ClerkLoginScreen(
                            sessionOverride: session,
                            googleIdTokenProviderOverride: provider,
                            nativeGoogleSignInEnabledOverride: true,
                            authContentOverride: const Text(
                              'email-password-form',
                            ),
                            showFallbackInitially: true,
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

      expect(find.text('المتابعة بحساب Google'), findsOneWidget);
      expect(find.text('email-password-form'), findsOneWidget);

      await tester.tap(find.byKey(const Key('native-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(provider.requests, 1);
      expect(session.receivedToken?.idToken, 'fake-google-id-token');
      expect(session.receivedToken?.firstName, 'Ahmed');
      expect(poppedResult, isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('native Google button sits below the Clerk card', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await pumpLogin(
        tester,
        session: _FakeClerkSession(),
        provider: _FakeGoogleIdTokenProvider(
          result: const GoogleIdTokenResult(idToken: 'fake-google-id-token'),
        ),
        flagEnabled: true,
      );
      final button = tester.getTopLeft(
        find.byKey(const Key('native-google-sign-in-button')),
      );
      final card = tester.getTopLeft(find.text('email-password-form'));
      expect(
        button.dy,
        greaterThan(card.dy),
        reason: 'the native button belongs under the Clerk card, not above it',
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('cancelled Google picker stays quiet without error banner', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeClerkSession();
      final provider = _FakeGoogleIdTokenProvider(result: null);
      await pumpLogin(
        tester,
        session: session,
        provider: provider,
        flagEnabled: true,
      );

      await tester.tap(find.byKey(const Key('native-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(provider.requests, 1);
      expect(session.receivedToken, isNull);
      expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('native Google sign-in errors surface in the error banner', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeClerkSession();
      final provider = _FakeGoogleIdTokenProvider(error: 'ApiException: 10');
      await pumpLogin(
        tester,
        session: session,
        provider: provider,
        flagEnabled: true,
      );

      await tester.tap(find.byKey(const Key('native-google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(
        find.text('إعدادات تسجيل الدخول بحساب Google غير مكتملة على هذا الجهاز.'),
        findsOneWidget,
      );
      expect(find.textContaining('ApiException'), findsNothing);
      final banner = tester.getRect(
        find.byKey(const Key('clerk-error-banner')),
      );
      final button = tester.getRect(
        find.byKey(const Key('native-google-sign-in-button')),
      );
      expect(
        banner.bottom,
        lessThanOrEqualTo(button.top),
        reason:
            'the error banner must sit above the form without overlapping it',
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
