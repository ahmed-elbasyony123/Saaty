import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform_capabilities.dart';
import 'package:saaty_journal/widgets/adaptive_modal.dart';

void main() {
  Future<void> openModal(
    WidgetTester tester,
    PlatformCapabilities caps, {
    ValueChanged<String?>? onResult,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  final result = await showAdaptiveModal<String>(
                    context: context,
                    capabilities: caps,
                    builder: (modalContext) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('modal-body'),
                        TextButton(
                          onPressed: () =>
                              Navigator.of(modalContext).pop('picked'),
                          child: const Text('modal-confirm'),
                        ),
                      ],
                    ),
                  );
                  onResult?.call(result);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows a bottom sheet on Android', (tester) async {
    await openModal(tester, const PlatformCapabilities.android());

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('modal-body'), findsOneWidget);
  });

  testWidgets('shows a centered dialog on desktop', (tester) async {
    await openModal(tester, const PlatformCapabilities.windows());

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('modal-body'), findsOneWidget);
  });

  testWidgets('returns the value the modal was popped with', (tester) async {
    String? result;
    await openModal(
      tester,
      const PlatformCapabilities.windows(),
      onResult: (value) => result = value,
    );

    await tester.tap(find.text('modal-confirm'));
    await tester.pumpAndSettle();

    expect(result, 'picked');
    expect(find.text('modal-body'), findsNothing);
  });
}
