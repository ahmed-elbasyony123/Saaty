import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/widgets/adaptive_modal.dart';

/// Desktop modals: a centered dialog, capped height, and Esc closes it.
void main() {
  Widget host(void Function(BuildContext) open) => MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => open(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

  testWidgets('on desktop it is a centered dialog with the width it is given',
      (tester) async {
    await tester.pumpWidget(host((context) {
      showAdaptiveModal<void>(
        context: context,
        capabilities: const PlatformCapabilities.windows(),
        desktopMaxWidth: 540,
        builder: (_) => const SizedBox(
          key: Key('content'),
          height: 200,
          child: Center(child: Text('inside')),
        ),
      );
    }));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('inside'), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('content'))).width,
        lessThanOrEqualTo(540));
  });

  testWidgets('it never grows past 85% of the window height', (tester) async {
    tester.view.physicalSize = const Size(1200, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host((context) {
      showAdaptiveModal<void>(
        context: context,
        capabilities: const PlatformCapabilities.windows(),
        desktopMaxWidth: 540,
        builder: (_) => const SizedBox(
          key: Key('tall'),
          height: 2000,
          child: Text('tall'),
        ),
      );
    }));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byKey(const Key('tall'))).height,
        lessThanOrEqualTo(600 * 0.85 + 1));
  });

  testWidgets('Esc closes the dialog', (tester) async {
    await tester.pumpWidget(host((context) {
      showAdaptiveModal<void>(
        context: context,
        capabilities: const PlatformCapabilities.windows(),
        desktopMaxWidth: 480,
        builder: (_) => const SizedBox(
          height: 120,
          child: Center(child: Text('closable')),
        ),
      );
    }));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('closable'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('closable'), findsNothing);
  });

  testWidgets('on mobile it is still a bottom sheet', (tester) async {
    await tester.pumpWidget(host((context) {
      showAdaptiveModal<void>(
        context: context,
        capabilities: const PlatformCapabilities.android(),
        builder: (_) => const SizedBox(
          height: 200,
          child: Center(child: Text('sheet')),
        ),
      );
    }));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(find.text('sheet'), findsOneWidget);
  });
}
