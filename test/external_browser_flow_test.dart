import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/external_browser_flow.dart';

void main() {
  group('a refocus only refreshes while a browser sign-in is pending', () {
    test('idle: refocusing the window does not touch the session', () {
      final flow = ExternalBrowserFlow();
      expect(flow.shouldRefreshOnResume, isFalse);
    });

    test('waiting: refocusing is what brings the callback home', () {
      final flow = ExternalBrowserFlow()..begin();
      expect(flow.shouldRefreshOnResume, isTrue);
    });

    test('cancelled: a dismissed browser never triggers a refresh', () {
      final flow = ExternalBrowserFlow()
        ..begin()
        ..cancel();
      expect(flow.shouldRefreshOnResume, isFalse);
      expect(flow.isCancelled, isTrue);
    });

    test('retry opens a fresh waiting period', () {
      final flow = ExternalBrowserFlow()
        ..begin()
        ..cancel()
        ..retry();
      expect(flow.isWaiting, isTrue);
      expect(flow.attempts, 0);
    });
  });

  group('attempts are bounded', () {
    test('it stops after the configured number of refreshes', () {
      final flow = ExternalBrowserFlow(maxAttempts: 3)..begin();
      expect(flow.registerAttempt(), isTrue);
      expect(flow.registerAttempt(), isTrue);
      expect(flow.registerAttempt(), isTrue);
      expect(flow.registerAttempt(), isFalse);
      // Giving up leaves it idle, so a later refocus does nothing.
      expect(flow.status, BrowserFlowStatus.idle);
      expect(flow.shouldRefreshOnResume, isFalse);
    });

    test('a cancelled flow never refreshes', () {
      final flow = ExternalBrowserFlow()..cancel();
      expect(flow.registerAttempt(), isFalse);
    });

    test('succeeding resets the counter', () {
      final flow = ExternalBrowserFlow()..begin();
      flow.registerAttempt();
      flow.succeed();
      expect(flow.attempts, 0);
      expect(flow.isWaiting, isFalse);
    });
  });
}
