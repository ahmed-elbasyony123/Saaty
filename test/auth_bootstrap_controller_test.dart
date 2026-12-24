import 'dart:async';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/auth_bootstrap_controller.dart';

ClerkAuthConfig _testConfig() => ClerkAuthConfig(
      publishableKey: 'pk_test_Y2xlcmsuZXhhbXBsZS5jb20k',
    );

void main() {
  group('AuthBootstrapController', () {
    test('unconfigured controller never probes or schedules retries', () async {
      var calls = 0;
      final controller = AuthBootstrapController(
        isConfigured: false,
        reachabilityProbe: () async {
          calls++;
          return true;
        },
      );
      addTearDown(controller.dispose);

      expect(await controller.probeConnectivity(), isFalse);
      expect(calls, 0);
      expect(controller.isOnline, isFalse);
      expect(controller.shouldMountClerk, isFalse);
      expect(controller.hasPendingRetry, isFalse);
    });

    test('probes non-blockingly, backs off on failure, and stops retrying when online', () async {
      var calls = 0;
      var online = false;
      final controller = AuthBootstrapController(
        config: _testConfig(),
        reachabilityProbe: () async {
          calls++;
          if (calls == 2) throw Exception('offline');
          return online;
        },
        backoffDelays: const [
          Duration(milliseconds: 15),
          Duration(milliseconds: 25),
        ],
      );
      addTearDown(controller.dispose);

      var notifications = 0;
      controller.addListener(() => notifications++);

      // First attempt fails -> stays offline and schedules retry.
      expect(await controller.probeConnectivity(), isFalse);
      expect(controller.isOnline, isFalse);
      expect(controller.shouldMountClerk, isFalse);
      expect(controller.backoffAttempt, 1);
      expect(controller.hasPendingRetry, isTrue);

      // Second attempt throws (backoff retry) -> schedules next backoff.
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(calls, 2);
      expect(controller.isOnline, isFalse);
      expect(controller.backoffAttempt, 2);

      // Flip network online before the next retry fires.
      online = true;
      await Future<void>.delayed(const Duration(milliseconds: 45));
      expect(calls, 3);
      expect(controller.isOnline, isTrue);
      expect(controller.shouldMountClerk, isTrue);
      expect(controller.backoffAttempt, 0);
      expect(controller.hasPendingRetry, isFalse);
      expect(notifications, 1);
    });

    test('concurrent probeConnectivity calls are single-flight', () async {
      var calls = 0;
      final gate = Completer<bool>();
      final controller = AuthBootstrapController(
        config: _testConfig(),
        reachabilityProbe: () {
          calls++;
          return gate.future;
        },
      );
      addTearDown(controller.dispose);

      final first = controller.probeConnectivity();
      final second = controller.probeConnectivity();
      expect(controller.isProbing, isTrue);
      expect(calls, 1);

      gate.complete(true);
      expect(await first, isTrue);
      expect(await second, isFalse);
      expect(calls, 1);
      expect(controller.isOnline, isTrue);
    });
  });
}
