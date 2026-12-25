import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/widgets/desktop/desktop_shortcuts.dart';

/// In-window shortcuts (#32): every documented key does something, nothing
/// fires while the user is typing, and a locked app listens to none of them.
void main() {
  Future<List<String>> pumpHost(
    WidgetTester tester, {
    bool enabled = true,
    bool withField = false,
  }) async {
    final fired = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DesktopShortcutHost(
            enabled: enabled,
            onStartPause: () => fired.add('startPause'),
            onQuickCheckin: () => fired.add('quickCheckin'),
            onToggleMiniMode: () => fired.add('miniMode'),
            onLockNow: () => fired.add('lockNow'),
            onOpenSettings: () => fired.add('settings'),
            onSelectTab: (index) => fired.add('tab${index + 1}'),
            onEscape: () => fired.add('escape'),
            child: Column(
              children: [
                if (withField) const TextField(),
                const Text('shell'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return fired;
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key,
      {bool ctrl = false}) async {
    if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  test('every shortcut carries the words the reference shows', () {
    final ids = saatyShortcuts.map((s) => s.id).toList();
    expect(ids.toSet().length, ids.length, reason: 'ids are unique');
    for (final shortcut in saatyShortcuts) {
      expect(shortcut.label.trim(), isNotEmpty);
      expect(shortcut.description.trim(), isNotEmpty);
      // A held key must not repeat a toggle.
      expect(shortcut.activator.includeRepeats, isFalse,
          reason: '${shortcut.id} repeats');
    }
  });

  testWidgets('Space starts and pauses from the shell', (tester) async {
    final fired = await pumpHost(tester);
    await press(tester, LogicalKeyboardKey.space);
    expect(fired, ['startPause']);
  });

  testWidgets('the Ctrl chords reach their actions', (tester) async {
    final fired = await pumpHost(tester);
    await press(tester, LogicalKeyboardKey.keyN, ctrl: true);
    await press(tester, LogicalKeyboardKey.keyM, ctrl: true);
    await press(tester, LogicalKeyboardKey.keyL, ctrl: true);
    await press(tester, LogicalKeyboardKey.comma, ctrl: true);
    for (var digit = 1; digit <= 5; digit++) {
      await press(
        tester,
        [LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2,
              LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4,
              LogicalKeyboardKey.digit5][digit - 1],
        ctrl: true,
      );
    }
    await press(tester, LogicalKeyboardKey.escape);

    expect(fired, [
      'quickCheckin',
      'miniMode',
      'lockNow',
      'settings',
      'tab1',
      'tab2',
      'tab3',
      'tab4',
      'tab5',
      'escape',
    ]);
  });

  testWidgets('a focused field keeps the Space it was given', (tester) async {
    final fired = await pumpHost(tester, withField: true);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'بذاكر');

    await press(tester, LogicalKeyboardKey.space);

    // The timer does not start, and the space goes to the field.
    expect(fired, isEmpty);
  });

  testWidgets('a focused field does not swallow the Ctrl chords',
      (tester) async {
    final fired = await pumpHost(tester, withField: true);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'بذاكر');

    // Space stays in the field...
    await press(tester, LogicalKeyboardKey.space);
    expect(fired, isEmpty);

    // ...but a chord with a modifier is a command, as in every desktop app.
    await press(tester, LogicalKeyboardKey.keyL, ctrl: true);
    await press(tester, LogicalKeyboardKey.keyN, ctrl: true);
    expect(fired, ['lockNow', 'quickCheckin']);
  });

  testWidgets('a locked shell listens to no shortcut', (tester) async {
    final fired = await pumpHost(tester, enabled: false);
    await press(tester, LogicalKeyboardKey.space);
    await press(tester, LogicalKeyboardKey.keyL, ctrl: true);
    expect(fired, isEmpty);
  });
}
