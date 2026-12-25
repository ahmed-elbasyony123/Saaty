import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/lock_screen.dart';
import 'package:saaty_journal/services/security_service.dart';

/// The desktop PIN gate (#32): 68 px keys, no biometric affordance, and the
/// physical keyboard works the way a Windows user expects.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.windows(),
    );
  });

  tearDown(AppDependencies.resetForTest);

  Future<List<int>> pumpLock(
    WidgetTester tester, {
    Size size = const Size(860, 620),
  }) async {
    final unlocks = <int>[];
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: LockScreen(
          expectedPinHash: SecurityService.hashPin('4821'),
          onUnlocked: () => unlocks.add(1),
        ),
      ),
    );
    // The mascot animates on a loop, so never pumpAndSettle here.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    return unlocks;
  }

  Future<void> type(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
    for (final key in keys) {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
  }

  testWidgets('the keys are 68 px and there is no biometric key',
      (tester) async {
    await pumpLock(tester);

    final keyOne = find
        .ancestor(of: find.text('1'), matching: find.byType(SizedBox))
        .first;
    expect(tester.getSize(keyOne), const Size(68, 68));
    expect(find.byIcon(Icons.fingerprint_rounded), findsNothing);
    expect(find.text('مسح'), findsOneWidget);
  });

  testWidgets('top-row digits unlock on the fourth digit', (tester) async {
    final unlocks = await pumpLock(tester);

    await type(tester, [
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit2,
    ]);
    expect(unlocks, isEmpty);

    await type(tester, [LogicalKeyboardKey.digit1]);
    expect(unlocks, hasLength(1));
  });

  testWidgets('numpad digits unlock too', (tester) async {
    final unlocks = await pumpLock(tester);

    await type(tester, [
      LogicalKeyboardKey.numpad4,
      LogicalKeyboardKey.numpad8,
      LogicalKeyboardKey.numpad2,
      LogicalKeyboardKey.numpad1,
    ]);

    expect(unlocks, hasLength(1));
  });

  testWidgets('Backspace takes one digit back', (tester) async {
    final unlocks = await pumpLock(tester);

    // 4 8 <backspace> 8 2 1 is 4821 only if the delete really removed the 8.
    await type(tester, [
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.backspace,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit1,
    ]);

    expect(unlocks, hasLength(1));
  });

  testWidgets('Esc empties the code', (tester) async {
    final unlocks = await pumpLock(tester);

    await type(tester, [
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit1,
    ]);

    expect(unlocks, hasLength(1));
  });

  testWidgets('nothing clips at the 860x620 minimum window', (tester) async {
    await pumpLock(tester, size: const Size(860, 620));
    expect(tester.takeException(), isNull);
  });
}
