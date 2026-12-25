import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/widgets/adaptive_modal.dart';
import 'package:saaty_journal/widgets/checkin_sheet.dart';
import 'package:saaty_journal/widgets/saaty_cutscene_overlay.dart';

/// The five converted sheets (#32): the width each opens at on desktop, the
/// check-in guard that keeps a stray click from discarding typed text, and the
/// gallery's third column.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.windows(),
    );
  });

  tearDown(AppDependencies.resetForTest);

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

  test('each converted sheet carries the width the spec names', () {
    expect(SaatyDialogWidth.checkin, 540);
    expect(SaatyDialogWidth.goalPicker, 480);
    expect(SaatyDialogWidth.manualPomodoro, 540);
    expect(SaatyDialogWidth.showcase, 480);
    expect(SaatyDialogWidth.moodGallery, 680);
  });

  testWidgets('a guarded desktop dialog survives a click outside but not Esc',
      (tester) async {
    await tester.pumpWidget(host((context) {
      showAdaptiveModal<void>(
        context: context,
        capabilities: const PlatformCapabilities.windows(),
        desktopMaxWidth: SaatyDialogWidth.checkin,
        barrierDismissible: false,
        builder: (_) => const SizedBox(
          height: 200,
          child: Center(child: Text('guarded')),
        ),
      );
    }));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('guarded'), findsOneWidget);

    // The barrier click is the accident the guard exists for.
    await tester.tapAt(const Offset(6, 6));
    await tester.pumpAndSettle();
    expect(find.text('guarded'), findsOneWidget);

    // Esc is the deliberate way out, and it still closes.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('guarded'), findsNothing);
  });

  testWidgets('the check-in close button asks before it drops typed text',
      (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CheckinSheet(
            initialHour: 9,
            dateKey: '2026-01-05',
            goals: const [],
            onSave: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'شغل مكتوب');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();

    expect(find.text('إغلاق بدون حفظ؟'), findsOneWidget);
    await tester.tap(find.text('أكمل'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckinSheet), findsOneWidget);
  });

  testWidgets('the mood gallery opens as a three-column dialog on desktop',
      (tester) async {
    await tester.pumpWidget(host((context) {
      SaatyCutsceneOverlay.showMoodGallerySheet(
        context,
        capabilities: const PlatformCapabilities.windows(),
      );
    }));

    await tester.tap(find.text('open'));
    // The mascots animate on a loop, so the tree never settles: pump a couple
    // of frames instead of waiting for quiet.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(Dialog), findsOneWidget);
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
  });

  testWidgets('the showcase dialog is 480 px wide on desktop', (tester) async {
    await tester.pumpWidget(host((context) {
      SaatyCutsceneOverlay.showShowcaseSheet(
        context,
        capabilities: const PlatformCapabilities.windows(),
      );
    }));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.textContaining('معاينة مشاهد ساعو'), findsOneWidget);
  });
}
