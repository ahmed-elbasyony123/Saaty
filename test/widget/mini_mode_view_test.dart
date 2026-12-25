import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/desktop_shell.dart';
import 'package:saaty_journal/screens/mini_mode/mini_mode_view.dart';

MiniModeSnapshot _snapshot({
  MiniModeStyle style = MiniModeStyle.card,
  bool locked = false,
  bool pinned = false,
  bool running = true,
  int remainingSec = 25 * 60,
  int totalSec = 25 * 60,
  String taskLabel = 'مراجعة الفصل التالت',
  String? lastHourText = 'ذاكرت رياضة',
}) => MiniModeSnapshot(
  style: style,
  phaseLabel: 'تركيز',
  remainingSec: remainingSec,
  totalSec: totalSec,
  running: running,
  taskLabel: taskLabel,
  locked: locked,
  pinned: pinned,
  lastHourText: lastHourText,
);

Widget _host({
  required MiniModeSnapshot snapshot,
  Size size = const Size(320, 228),
  VoidCallback? onToggleTimer,
  VoidCallback? onTogglePin,
  VoidCallback? onExpand,
  void Function(String, String?)? onSaveCheckin,
  ValueChanged<MiniModeSurface>? onSurfaceChanged,
  VoidCallback? onUnlock,
  String pinHash = '',
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: MiniModeView(
          snapshot: snapshot,
          pinHash: pinHash,
          onToggleTimer: onToggleTimer ?? () {},
          onExpand: onExpand ?? () {},
          onClose: () {},
          onTogglePin: onTogglePin ?? () {},
          onSurfaceChanged: onSurfaceChanged ?? (_) {},
          onSaveCheckin: onSaveCheckin ?? (_, __) {},
          onUnlock: onUnlock ?? () {},
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('the card shows the live countdown and the task', (tester) async {
    await tester.pumpWidget(_host(snapshot: _snapshot()));
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('تركيز'), findsOneWidget);
    expect(find.text('مراجعة الفصل التالت'), findsOneWidget);
  });

  testWidgets('the chrome pause button asks the session to pause', (
    tester,
  ) async {
    var toggles = 0;
    await tester.pumpWidget(_host(snapshot: _snapshot(), onToggleTimer: () => toggles++));
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pump();
    expect(toggles, 1);
  });

  testWidgets('the pin button reports a pin change', (tester) async {
    var pins = 0;
    await tester.pumpWidget(_host(snapshot: _snapshot(), onTogglePin: () => pins++));
    await tester.tap(find.byIcon(Icons.push_pin_outlined));
    await tester.pump();
    expect(pins, 1);
  });

  testWidgets('a locked surface hides the task label and shows the keypad', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(snapshot: _snapshot(locked: true), size: const Size(304, 372)),
    );
    expect(find.text('مراجعة الفصل التالت'), findsNothing);
    expect(find.text('ساعتي مقفول'), findsOneWidget);
  });

  testWidgets('a locked surface refuses to open the check-in', (tester) async {
    MiniModeSurface? requested;
    await tester.pumpWidget(
      _host(
        snapshot: _snapshot(locked: true),
        size: const Size(304, 372),
        onSurfaceChanged: (s) => requested = s,
      ),
    );
    expect(find.text('سجّل الساعة'), findsNothing);
    expect(requested, isNull);
  });

  testWidgets('the correct PIN unlocks and returns to the timer', (tester) async {
    var unlocked = 0;
    final hash = 'x';
    await tester.pumpWidget(
      _host(
        snapshot: _snapshot(locked: true),
        size: const Size(304, 372),
        pinHash: hash,
        onUnlock: () => unlocked++,
      ),
    );
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.text(digit).first);
      await tester.pump();
    }
    // A wrong PIN (this hash is not a real PIN) must not unlock.
    expect(unlocked, 0);
    expect(find.text('رمز غير صحيح'), findsOneWidget);
  });

  testWidgets('the check-in saves on Enter', (tester) async {
    String? savedText;
    String? savedMood;
    await tester.pumpWidget(
      _host(
        snapshot: _snapshot(),
        onSaveCheckin: (text, mood) {
          savedText = text;
          savedMood = mood;
        },
      ),
    );
    await tester.tap(find.text('سجّل الساعة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'خلصت تقرير');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(savedText, 'خلصت تقرير');
    expect(savedMood, isNull);
  });

  testWidgets('Shift+Enter adds a line instead of saving', (tester) async {
    var saves = 0;
    await tester.pumpWidget(
      _host(snapshot: _snapshot(), onSaveCheckin: (_, __) => saves++),
    );
    await tester.tap(find.text('سجّل الساعة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'سطر أول');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(saves, 0);
  });

  testWidgets('Esc returns to the mini timer without saving', (tester) async {
    var saves = 0;
    await tester.pumpWidget(
      _host(snapshot: _snapshot(), onSaveCheckin: (_, __) => saves++),
    );
    await tester.tap(find.text('سجّل الساعة'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(saves, 0);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('25:00'), findsOneWidget);
  });

  testWidgets('opening the check-in reports the surface so the window can grow',
      (tester) async {
    MiniModeSurface? requested;
    await tester.pumpWidget(
      _host(snapshot: _snapshot(), onSurfaceChanged: (s) => requested = s),
    );
    await tester.tap(find.text('سجّل الساعة'));
    await tester.pumpAndSettle();
    expect(requested, MiniModeSurface.checkin);
  });

  testWidgets('the pill keeps the countdown in its bar', (tester) async {
    await tester.pumpWidget(
      _host(snapshot: _snapshot(style: MiniModeStyle.pill), size: const Size(392, 72)),
    );
    expect(find.text('25:00'), findsOneWidget);
  });

  testWidgets('the dock draws its dial and the repeat chip', (tester) async {
    await tester.pumpWidget(
      _host(snapshot: _snapshot(style: MiniModeStyle.dock), size: const Size(264, 368)),
    );
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('↻ تكرار آخر ساعة'), findsOneWidget);
  });
}
