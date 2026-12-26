import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/widgets/clerk_account_card.dart';

class _FakeGoogleIdTokenProvider extends GoogleIdTokenProvider {
  _FakeGoogleIdTokenProvider({this.configured = false, this.error});

  final bool configured;
  final Object? error;

  @override
  bool get isConfigured => configured;

  @override
  Future<GoogleIdTokenResult?> requestIdToken() async {
    if (error != null) throw error!;
    return null;
  }

  @override
  Future<void> signOut() async {}
}

class _FakeSession extends ClerkSignInSession {
  _FakeSession({
    this.signedIn = false,
    this.pendingAuth = false,
    this.unavailable = false,
    this.browserGoogle = true,
    this.nativeGoogle = false,
  });

  bool signedIn;
  bool pendingAuth;
  bool unavailable;
  bool browserGoogle;
  bool nativeGoogle;
  int refreshes = 0;
  int initRetries = 0;
  int browserGoogleCalls = 0;

  @override
  bool get hasUser => signedIn;

  @override
  bool get isUnavailable => unavailable;

  @override
  bool get hasPendingAuthFlow => pendingAuth;

  @override
  bool get supportsGoogleOAuth => browserGoogle;

  @override
  bool get supportsGoogleIdToken => nativeGoogle;

  @override
  Future<void> signInWithGoogleBrowser(BuildContext context) async {
    browserGoogleCalls++;
  }

  @override
  Future<void> refresh() async {
    refreshes++;
  }

  @override
  Future<void> retryInitialization() async {
    initRetries++;
    unavailable = false;
  }
}

void main() {
  Future<void> pumpScreen(
    WidgetTester tester,
    _FakeSession session, {
    Size size = const Size(1280, 800),
    GoogleIdTokenProvider? googleProvider,
    bool? nativeFlag,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ClerkLoginScreen(
          sessionOverride: session,
          googleIdTokenProviderOverride: googleProvider,
          nativeGoogleSignInEnabledOverride: nativeFlag,
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> cycleBackgroundToResume(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  testWidgets('the sign-in card is bounded on a wide window', (tester) async {
    await pumpScreen(tester, _FakeSession());

    final width = tester.getSize(find.byKey(const Key('saaty-auth-card'))).width;
    expect(width, lessThanOrEqualTo(440));
    expect(width, greaterThan(200));
  });

  testWidgets('a narrow window still gets the full width', (tester) async {
    await pumpScreen(tester, _FakeSession(), size: const Size(390, 800));

    final width = tester.getSize(find.byKey(const Key('saaty-auth-card'))).width;
    expect(width, greaterThan(300));
    expect(width, lessThanOrEqualTo(390));
  });

  testWidgets('a cold open does not enter the confirming state',
      (tester) async {
    final session = _FakeSession();
    await pumpScreen(tester, session);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('جاري تأكيد تسجيل الدخول...'), findsNothing);
    expect(session.refreshes, 0);
  });

  testWidgets('a real browser hand-off confirms when the user comes back',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final session = _FakeSession(browserGoogle: true);
      await pumpScreen(tester, session);

      await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
      await tester.pump();
      expect(session.browserGoogleCalls, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(find.text('جاري تأكيد تسجيل الدخول...'), findsOneWidget);
      expect(session.refreshes, 1);

      await tester.tap(find.text('إلغاء'));
      await tester.pump();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Android waits for the OAuth deep link before refreshing',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeSession(nativeGoogle: true, browserGoogle: true);
      await pumpScreen(
        tester,
        session,
        size: const Size(390, 844),
        googleProvider: _FakeGoogleIdTokenProvider(
          configured: true,
          error: 'ApiException: 10',
        ),
        nativeFlag: true,
      );

      // Native failure automatically falls back to browser OAuth.
      await tester.tap(find.byKey(const Key('saaty-google-sign-in-button')));
      await tester.pump();
      expect(session.browserGoogleCalls, 1);

      await cycleBackgroundToResume(tester);

      // Inside the deep-link head start window, do not race parseDeepLink.
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump();
      expect(session.refreshes, 0);
      expect(find.text('جاري تأكيد تسجيل الدخول...'), findsNothing);

      // After the head start expires, fall back to polling.
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pump();
      expect(session.refreshes, 1);
      expect(find.text('جاري تأكيد تسجيل الدخول...'), findsOneWidget);

      await tester.tap(find.text('إلغاء'));
      await tester.pump();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'backgrounding with stale pending auth and no browser hand-off never spins',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeSession(pendingAuth: true);
      await pumpScreen(tester, session, size: const Size(390, 844));

      await cycleBackgroundToResume(tester);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();

      expect(find.text('جاري تأكيد تسجيل الدخول...'), findsNothing);
      expect(session.refreshes, 0);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'unavailable Clerk environment renders an error card with retry instead '
      'of a blank screen', (tester) async {
    final session = _FakeSession(unavailable: true);
    await pumpScreen(tester, session);

    expect(find.byKey(const Key('clerk-unavailable-card')), findsOneWidget);
    expect(find.text('تعذّر الاتصال بخدمة تسجيل الدخول'), findsOneWidget);
    expect(find.byKey(const Key('saaty-auth-card')), findsNothing);

    await tester.tap(find.byKey(const Key('clerk-unavailable-retry')));
    await tester.pumpAndSettle();

    expect(session.initRetries, 1);
    expect(find.byKey(const Key('clerk-unavailable-card')), findsNothing);
    expect(find.byKey(const Key('saaty-auth-card')), findsOneWidget);
  });

  testWidgets('a resumed session completes the login instead of spinning',
      (tester) async {
    final session = _FakeSession(signedIn: true);
    await pumpScreen(tester, session);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('جاري تأكيد تسجيل الدخول...'), findsNothing);
  });
}
