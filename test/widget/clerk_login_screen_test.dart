import 'package:flutter/foundation.dart' show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/widgets/clerk_account_card.dart';

/// A stand-in for the Clerk component. It is deliberately greedy - it asks for
/// every pixel it is offered, the way the real component did on a maximised
/// window - so a container that does not bound it shows up as a 1280-wide bar.
class _GreedyClerkCard extends StatelessWidget {
  const _GreedyClerkCard();

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('stub-clerk-card'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          height: 44,
          width: double.infinity,
          child: ColoredBox(color: Color(0xFF6C47FF)),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(onPressed: () {}, child: const Text('Continue')),
        ),
      ],
    );
  }
}

class _FakeSession extends ClerkSignInSession {
  _FakeSession({
    this.signedIn = false,
    this.pendingAuth = false,
    this.unavailable = false,
    this.browserGoogle = true,
  });

  bool signedIn;
  bool pendingAuth;
  bool unavailable;
  bool browserGoogle;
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
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ClerkLoginScreen(
          sessionOverride: session,
          authContentOverride: const _GreedyClerkCard(),
          showFallbackInitially: true,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the sign-in card is bounded on a wide window', (tester) async {
    await pumpScreen(tester, _FakeSession());

    final width = tester.getSize(find.byKey(const Key('stub-clerk-card'))).width;
    // The window is 1280 wide. The card has to stay a card, and the bound is a
    // maximum, so it must also be given real width rather than collapsing.
    expect(width, lessThanOrEqualTo(440));
    expect(width, greaterThan(200));
  });

  testWidgets('a narrow window still gets the full width', (tester) async {
    await pumpScreen(tester, _FakeSession(), size: const Size(390, 800));

    final width = tester.getSize(find.byKey(const Key('stub-clerk-card'))).width;
    expect(width, greaterThan(300));
    expect(width, lessThanOrEqualTo(390));
  });

  testWidgets('a cold open does not enter the confirming state',
      (tester) async {
    final session = _FakeSession();
    await pumpScreen(tester, session);

    // The window comes up and takes focus: a resume with no foreground change
    // before it. Nothing was sent to a browser, so nothing may be confirmed.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('جاري تأكيد تسجيل الدخول...'), findsNothing);
    expect(session.refreshes, 0);
  });

  testWidgets('a real hand-off still confirms when the user comes back',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final session = _FakeSession(pendingAuth: true);
      await pumpScreen(tester, session);

      // The user clicks sign in, the browser opens and the app leaves the
      // foreground. On Windows that is `inactive` (often `hidden`) and not
      // necessarily `paused`, so every non-resumed state has to count.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(find.text('جاري تأكيد تسجيل الدخول...'), findsOneWidget);
      expect(session.refreshes, 1);

      // The retry timer would otherwise outlive the test.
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
      final session = _FakeSession(pendingAuth: true);
      await pumpScreen(tester, session);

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
      'backgrounding with no sign-in in flight never shows confirming spinner',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeSession(pendingAuth: false);
      await pumpScreen(tester, session);

      // Screen locks / user opens notification shade without tapping sign-in.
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
    expect(find.byKey(const Key('stub-clerk-card')), findsNothing);

    await tester.tap(find.byKey(const Key('clerk-unavailable-retry')));
    await tester.pumpAndSettle();

    expect(session.initRetries, 1);
    expect(find.byKey(const Key('clerk-unavailable-card')), findsNothing);
    expect(find.byKey(const Key('stub-clerk-card')), findsOneWidget);
  });

  testWidgets('a resumed session completes the login instead of spinning',
      (tester) async {
    final session = _FakeSession(signedIn: true);
    await pumpScreen(tester, session);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    // Already signed in when the resume arrives: straight out, no spinner.
    expect(find.text('جاري تأكيد تسجيل الدخول...'), findsNothing);
  });

  testWidgets(
      'SaatyAuthCard ignores stale pending auth on background/resume',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final session = _FakeSession(pendingAuth: true);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ClerkLoginScreen(
            sessionOverride: session,
            showFallbackInitially: false,
          ),
        ),
      );
      await tester.pump();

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
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();

      expect(find.text('جاري تأكيد تسجيل الدخول...'), findsNothing);
      expect(session.refreshes, 0);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'SaatyAuthCard browser Google hand-off confirms on resume',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final session = _FakeSession(pendingAuth: false, browserGoogle: true);
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ClerkLoginScreen(
            sessionOverride: session,
            showFallbackInitially: false,
          ),
        ),
      );
      await tester.pump();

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
}
