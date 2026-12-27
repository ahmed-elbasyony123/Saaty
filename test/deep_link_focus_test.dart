import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/app_deep_link_router.dart';

void main() {
  group('focus widget links (#168)', () {
    test('recognises both widget links and nothing else', () {
      expect(AppDeepLinkRouter.isFocusLink(Uri.parse('saaty://focus')), isTrue);
      expect(
        AppDeepLinkRouter.isFocusLink(Uri.parse('saaty://focus/start')),
        isTrue,
      );
      expect(AppDeepLinkRouter.isFocusLink(Uri.parse('saaty://room/abcd')), isFalse);
      expect(AppDeepLinkRouter.isFocusLink(null), isFalse);

      expect(
        AppDeepLinkRouter.wantsFocusStart(Uri.parse('saaty://focus/start')),
        isTrue,
      );
      expect(
        AppDeepLinkRouter.wantsFocusStart(Uri.parse('saaty://focus')),
        isFalse,
      );
    });

    test('delivers a start request once navigation is allowed', () {
      final calls = <bool>[];
      final router = AppDeepLinkRouter(onOpenFocus: ({required bool start}) {
        calls.add(start);
      });
      addTearDown(router.dispose);

      // Queued: the app is still loading, so the request must wait.
      expect(router.handleUri(Uri.parse('saaty://focus/start')), isTrue);
      expect(calls, isEmpty);
      expect(router.pendingFocusStart, isTrue);

      router.updateNavigationGate(
        loading: false,
        onboardingDone: true,
        isLocked: false,
      );
      expect(calls, [true]);
      expect(router.pendingFocusStart, isNull);
    });

    test('a locked app holds the request until it is unlocked', () {
      final calls = <bool>[];
      final router = AppDeepLinkRouter(onOpenFocus: ({required bool start}) {
        calls.add(start);
      });
      addTearDown(router.dispose);

      router.updateNavigationGate(
        loading: false,
        onboardingDone: true,
        isLocked: true,
      );
      router.handleUri(Uri.parse('saaty://focus/start'));
      expect(calls, isEmpty);

      router.updateNavigationGate(
        loading: false,
        onboardingDone: true,
        isLocked: false,
      );
      expect(calls, [true]);
    });

    test('a plain focus tap opens without starting', () {
      final calls = <bool>[];
      final router = AppDeepLinkRouter(onOpenFocus: ({required bool start}) {
        calls.add(start);
      });
      addTearDown(router.dispose);
      router.updateNavigationGate(
        loading: false,
        onboardingDone: true,
        isLocked: false,
      );

      router.handleUri(Uri.parse('saaty://focus'));
      expect(calls, [false]);
    });
  });
}
