import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/app_deep_link_router.dart';
import 'package:saaty_journal/app/auth_bootstrap_controller.dart';
import 'package:saaty_journal/app/saaty_app.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_controller.dart';

class _FakeClerkScope extends InheritedWidget {
  const _FakeClerkScope({required super.child});

  @override
  bool updateShouldNotify(covariant _FakeClerkScope oldWidget) => false;
}

class _StatefulCountdownStub extends StatefulWidget {
  const _StatefulCountdownStub({super.key});

  @override
  State<_StatefulCountdownStub> createState() => _StatefulCountdownStubState();
}

class _StatefulCountdownStubState extends State<_StatefulCountdownStub> {
  int remainingSeconds = 1500;

  void tick() => setState(() => remainingSeconds -= 1);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('rem:$remainingSeconds'),
          ElevatedButton(
            onPressed: tick,
            child: const Text('tick'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(
                    body: Text('active_route'),
                  ),
                ),
              );
            },
            child: const Text('push'),
          ),
        ],
      ),
    );
  }
}

void main() {
  tearDown(() {
    AppDependencies.resetForTest();
  });

  testWidgets(
    'SaatyApp preserves widget tree, active route, open dialog, and timer state across offline to online Clerk mount',
    (tester) async {
      var online = false;
      final deps = AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
      );
      final controller = AppController(dependencies: deps);
      addTearDown(controller.dispose);

      final router = AppDeepLinkRouter();
      addTearDown(router.dispose);

      final authBootstrap = AuthBootstrapController(
        config: ClerkAuthConfig(
          publishableKey: 'pk_test_Y2xlcmsuZXhhbXBsZS5jb20k',
        ),
        reachabilityProbe: () async => online,
        backoffDelays: const [Duration(hours: 1)],
      );
      addTearDown(authBootstrap.dispose);

      final stubKey = GlobalKey<_StatefulCountdownStubState>();

      await tester.pumpWidget(
        SaatyApp(
          dependencies: deps,
          controller: controller,
          authBootstrap: authBootstrap,
          deepLinkRouter: router,
          autoInitController: false,
          attachPlatformLinks: false,
          homeOverride: _StatefulCountdownStub(key: stubKey),
          clerkHostBuilder: (context, config, child) =>
              _FakeClerkScope(child: child),
        ),
      );
      await tester.pump();

      expect(find.byType(_FakeClerkScope), findsNothing);
      final stateBefore = stubKey.currentState!;
      expect(find.text('rem:1500'), findsOneWidget);

      // Simulate timer ticking down.
      await tester.tap(find.text('tick'));
      await tester.pump();
      expect(find.text('rem:1499'), findsOneWidget);

      // Push an active route and open a dialog on top of it.
      await tester.tap(find.text('push'));
      await tester.pumpAndSettle();
      expect(find.text('active_route'), findsOneWidget);

      showDialog<void>(
        context: controller.navigatorKey.currentContext!,
        builder: (_) => const AlertDialog(title: Text('open_dialog')),
      );
      await tester.pumpAndSettle();
      expect(find.text('open_dialog'), findsOneWidget);

      // Transition offline -> online so Clerk host wraps the keyed MaterialApp.
      online = true;
      await authBootstrap.probeConnectivity();
      await tester.pump();

      expect(find.byType(_FakeClerkScope), findsOneWidget);
      expect(find.text('open_dialog'), findsOneWidget);
      expect(find.text('active_route'), findsOneWidget);
      expect(identical(stubKey.currentState, stateBefore), isTrue);
      expect(stubKey.currentState!.remainingSeconds, 1499);
    },
  );
}
