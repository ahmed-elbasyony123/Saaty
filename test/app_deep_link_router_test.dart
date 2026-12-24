import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/app_deep_link_router.dart';

void main() {
  _quitRouteTests();

  group('AppDeepLinkRouter oauth-callback buffering', () {
    test('replays early saaty://oauth-callback URIs in FIFO order before subscription', () async {
      final router = AppDeepLinkRouter();
      addTearDown(router.dispose);

      final first = Uri.parse('saaty://oauth-callback?code=one');
      final second = Uri.parse('saaty://oauth-callback?code=two');

      expect(router.handleUri(first), isTrue);
      expect(router.handleUri(second), isTrue);

      final received = <Uri?>[];
      final sub = router.oauthCallbackStream.listen(received.add);
      addTearDown(sub.cancel);

      await pumpEventQueue();
      expect(received, [first, second]);

      // Live delivery after subscription.
      final third = Uri.parse('saaty://oauth-callback?code=three');
      expect(router.handleUri(third), isTrue);
      await pumpEventQueue();
      expect(received, [first, second, third]);
    });

    test('supports re-subscription without duplicating already-replayed callbacks', () async {
      final router = AppDeepLinkRouter();
      addTearDown(router.dispose);

      final early = Uri.parse('saaty://oauth-callback?code=early');
      router.handleUri(early);

      final firstBatch = <Uri?>[];
      final sub1 = router.oauthCallbackStream.listen(firstBatch.add);
      await pumpEventQueue();
      expect(firstBatch, [early]);
      await sub1.cancel();

      final secondBatch = <Uri?>[];
      final sub2 = router.oauthCallbackStream.listen(secondBatch.add);
      addTearDown(sub2.cancel);
      await pumpEventQueue();
      expect(secondBatch, isEmpty);

      final later = Uri.parse('saaty://oauth-callback?code=later');
      router.handleUri(later);
      await pumpEventQueue();
      expect(secondBatch, [later]);
    });
  });

  group('AppDeepLinkRouter room link gating', () {
    test('queues saaty://room/<code> until loading, onboarding, and PIN lock clear', () {
      final opened = <String>[];
      final router = AppDeepLinkRouter(
        onOpenRoom: (code) {
          opened.add(code);
          return true;
        },
      );
      addTearDown(router.dispose);

      expect(router.handleUri(Uri.parse('saaty://room/FOCUS-1')), isTrue);
      expect(router.pendingRoomCode, 'FOCUS-1');
      expect(opened, isEmpty);

      // Still loading.
      router.updateNavigationGate(
        loading: true,
        onboardingDone: true,
        isLocked: false,
      );
      expect(opened, isEmpty);

      // Onboarding incomplete.
      router.updateNavigationGate(
        loading: false,
        onboardingDone: false,
        isLocked: false,
      );
      expect(opened, isEmpty);

      // PIN locked.
      router.updateNavigationGate(
        loading: false,
        onboardingDone: true,
        isLocked: true,
      );
      expect(opened, isEmpty);
      expect(router.pendingRoomCode, 'FOCUS-1');

      // Unlocked -> released immediately.
      router.updateNavigationGate(
        loading: false,
        onboardingDone: true,
        isLocked: false,
      );
      expect(opened, ['FOCUS-1']);
      expect(router.pendingRoomCode, isNull);
    });

    test('supports query parameter format and keeps queued if navigator is not ready', () {
      final opened = <String>[];
      var navReady = false;
      final router = AppDeepLinkRouter(
        onOpenRoom: (code) {
          if (!navReady) return false;
          opened.add(code);
          return true;
        },
      );
      addTearDown(router.dispose);

      router.updateNavigationGate(
        loading: false,
        onboardingDone: true,
        isLocked: false,
      );
      expect(router.handleUri(Uri.parse('saaty://room?code=TEAM-42')), isTrue);
      expect(opened, isEmpty);
      expect(router.pendingRoomCode, 'TEAM-42');

      navReady = true;
      router.flushPendingRoom();
      expect(opened, ['TEAM-42']);
      expect(router.pendingRoomCode, isNull);
    });

    test('ignores unrecognized URIs and attaches cold-start + stream sources', () async {
      final streamCtrl = StreamController<Uri>();
      addTearDown(streamCtrl.close);
      final opened = <String>[];
      final router = AppDeepLinkRouter(
        onOpenRoom: (code) {
          opened.add(code);
          return true;
        },
      );
      addTearDown(router.dispose);

      expect(router.handleUri(Uri.parse('https://example.com')), isFalse);
      expect(router.handleUri(null), isFalse);

      await router.attachLinkSource(
        getInitialLink: () async => Uri.parse('saaty://oauth-callback?cold=1'),
        uriStream: streamCtrl.stream,
      );

      final oauth = <Uri?>[];
      final sub = router.oauthCallbackStream.listen(oauth.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(oauth, [Uri.parse('saaty://oauth-callback?cold=1')]);

      router.updateNavigationGate(
        loading: false,
        onboardingDone: true,
        isLocked: false,
      );
      streamCtrl.add(Uri.parse('saaty://room/LIVE-9'));
      await pumpEventQueue();
      expect(opened, ['LIVE-9']);

      router.dispose();
      expect(router.handleUri(Uri.parse('saaty://room/AFTER')), isFalse);
    });
  });
}

void _quitRouteTests() {
  group('saaty://quit', () {
    test('asks the app to leave', () {
      var quits = 0;
      final router = AppDeepLinkRouter(onQuitRequested: () => quits++);

      final handled = router.handleUri(Uri.parse('saaty://quit'));

      expect(handled, isTrue);
      expect(quits, 1);
    });

    test('is recognised as a quit request and nothing else', () {
      expect(AppDeepLinkRouter.isQuitRequest(Uri.parse('saaty://quit')), isTrue);
      expect(
        AppDeepLinkRouter.isQuitRequest(Uri.parse('saaty://room/AB12')),
        isFalse,
      );
      expect(AppDeepLinkRouter.isQuitRequest(null), isFalse);
    });

    test('a quit link never becomes a room code', () {
      final router = AppDeepLinkRouter();
      router.handleUri(Uri.parse('saaty://quit'));
      expect(router.pendingRoomCode, isNull);
    });
  });
}
