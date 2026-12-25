import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/desktop/desktop_shell_policy.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/settings/desktop_section.dart';
import 'package:saaty_journal/services/settings_sync_codec.dart';
import 'package:saaty_journal/widgets/desktop/desktop_shortcuts.dart';

/// The Desktop & Tray section (#32): every row writes a device-local setting,
/// and the key reference is the real binding list rather than a copy.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.windows(),
    );
  });

  tearDown(AppDependencies.resetForTest);

  Future<List<AppSettings>> pumpSection(
    WidgetTester tester, {
    AppSettings? settings,
    Future<void> Function()? onRecenter,
  }) async {
    final changes = <AppSettings>[];
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DesktopSection(
              settings: settings ?? AppSettings(),
              onSettingsChanged: (next) async => changes.add(next),
              onRecenterWindow: onRecenter,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return changes;
  }

  testWidgets('the tray toggles write the settings they name', (tester) async {
    final changes = await pumpSection(tester);

    await tester.tap(find.text('العدّ التنازلي في تلميح شريط النظام'));
    await tester.pumpAndSettle();
    expect(changes.single.trayCountdown, isFalse);

    await tester.tap(find.text('إغلاق النافذة يخفيها في شريط النظام'));
    await tester.pumpAndSettle();
    expect(changes.last.closeToTray, isFalse);

    await tester.tap(find.text('التشغيل عند بدء تشغيل ويندوز'));
    await tester.pumpAndSettle();
    expect(changes.last.launchAtStartup, isTrue);
  });

  testWidgets('a session preset sets the session length', (tester) async {
    final changes = await pumpSection(tester);

    await tester.tap(find.byKey(const ValueKey('desktop-session-90')));
    await tester.pumpAndSettle();

    expect(changes.single.focusMinutes, 90);
  });

  testWidgets('the window row asks the app to recenter', (tester) async {
    var recentered = 0;
    await pumpSection(tester, onRecenter: () async => recentered++);

    await tester.tap(find.text('موضع النافذة'));
    await tester.pumpAndSettle();

    expect(recentered, 1);
  });

  testWidgets('the reference lists every binding in saatyShortcuts',
      (tester) async {
    await pumpSection(tester);

    for (final shortcut in saatyShortcuts) {
      if (shortcut.id.startsWith('tab')) continue;
      expect(find.text(shortcut.label), findsWidgets, reason: shortcut.id);
      expect(
        find.text(shortcut.description),
        findsOneWidget,
        reason: shortcut.id,
      );
    }
    expect(ShortcutReference.rows().where((r) => r.keys.contains('…')).length, 1);
  });

  test('the tray tooltip honours the countdown switch', () {
    expect(
      DesktopShellPolicy.trayTooltip(
        timerRunning: true,
        remainingSeconds: 65,
        countdownEnabled: false,
      ),
      isNot(contains('01:05')),
    );
    expect(
      DesktopShellPolicy.trayTooltip(timerRunning: true, remainingSeconds: 65),
      contains('01:05'),
    );
  });

  test('trayCountdown stays on the device', () {
    expect(
      SettingsSyncCodec.bucketOf('trayCountdown'),
      SettingsSyncBucket.deviceLocal,
    );
  });
}
