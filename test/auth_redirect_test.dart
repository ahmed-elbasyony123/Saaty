import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/app_deep_link_router.dart';
import 'package:saaty_journal/app/auth_bootstrap_controller.dart';

/// The zero-WebView invariant: every strategy that leaves the app to finish
/// must get a redirect back, or Clerk falls back to an embedded WebView, which
/// does not work on Windows.
void main() {
  final redirectStrategies = <String, clerk.Strategy>{
    'oauth google': clerk.Strategy.oauthGoogle,
    'oauth github': clerk.Strategy.oauthGithub,
    'oauth apple': clerk.Strategy.oauthApple,
    'oauth custom': const clerk.Strategy(name: 'oauth_custom', provider: 'acme'),
    'oauth token': clerk.Strategy.oauthTokenGoogle,
    'email link': clerk.Strategy.emailLink,
    'enterprise sso': clerk.Strategy.enterpriseSSO,
  };

  final inAppStrategies = <String, clerk.Strategy>{
    'password': clerk.Strategy.password,
    'passkey': clerk.Strategy.passkey,
  };

  group('redirect strategies', () {
    for (final entry in redirectStrategies.entries) {
      test('${entry.key} gets the app redirect', () {
        final uri = AuthBootstrapController.redirectFor(entry.value);
        expect(uri, isNotNull, reason: entry.key);
        expect(uri.toString(), AppDeepLinkRouter.oauthRedirectUri);
      });
    }

    test('the redirect is the one Clerk is told to allowlist', () {
      // Same string in the dashboard and in the OS handler; a mismatch here is
      // a browser tab that opens and never comes back.
      expect(
        AuthBootstrapController.redirectFor(clerk.Strategy.oauthGoogle)
            .toString(),
        'saaty://oauth-callback',
      );
    });
  });

  group('in-app strategies', () {
    for (final entry in inAppStrategies.entries) {
      test('${entry.key} needs no redirect', () {
        expect(
          AuthBootstrapController.redirectFor(entry.value),
          isNull,
          reason: entry.key,
        );
      });
    }
  });

  group('the strategy predicates agree with Clerk', () {
    test('every redirect strategy is recognised as one', () {
      for (final entry in redirectStrategies.entries) {
        expect(
          AuthBootstrapController.isRedirectStrategy(entry.value),
          isTrue,
          reason: entry.key,
        );
      }
    });

    test('password and passkey are not redirect strategies', () {
      for (final entry in inAppStrategies.entries) {
        expect(
          AuthBootstrapController.isRedirectStrategy(entry.value),
          isFalse,
          reason: entry.key,
        );
      }
    });
  });
}
