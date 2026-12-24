import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/main_shell.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/widgets/desktop/desktop_sidebar.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Navigation from the shell's own chrome, while a session is running.
///
/// Ahmed pressed الرئيسية during a live Pomodoro, expecting the session to
/// shrink and the app to go home. Nothing happened, because the shell's
/// destination handler only wrote the tab index, which was already 0, and the
/// full-screen session stayed on top.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppController controller;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    controller = AppController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: InMemoryAppDataStore(),
        settings: InMemorySettingsStore(),
        reminders: RecordingReminderGateway(),
        haptics: NoopHapticsGateway(),
        sound: NoopSoundGateway(),
      ),
    );
    // The first-run tour is a full-screen overlay that would swallow the taps
    // this file is about; Ahmed had already finished it on the build he used.
    await controller.updateSettings(
      controller.settings.copyWith(tourDone: true),
    );
  });

  tearDown(() {
    controller.dispose();
  });

  /// Puts a live session on screen in full mode: running, cinema on, home tab.
  void startFullScreenSession() {
    controller.updateFloatingTimer(
      running: true,
      remainingSec: 1500,
      phaseLabel: 'تركيز',
      taskLabel: 'العمل على أهم مهمة اليوم',
    );
    controller.restoreFullTimer();
    expect(controller.activeTimerRunning, isTrue);
    expect(controller.cinemaMode, isTrue);
  }

  /// The sidebar's own copy of a destination label; the title bar carries the
  /// active screen's label too, so a bare text finder is ambiguous.
  Finder sidebarLabel(String label) => find.descendant(
        of: find.byType(DesktopSidebar),
        matching: find.text(label),
      );

  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: MainShell(controller: controller)),
    );
    await tester.pump();
  }

  testWidgets(
      'tapping the destination already showing shrinks a full-screen session',
      (tester) async {
    startFullScreenSession();
    await pumpShell(tester);

    // The sidebar is on screen during the session, so it looks live.
    expect(sidebarLabel('الرئيسية'), findsOneWidget);

    await tester.tap(sidebarLabel('الرئيسية'));
    await tester.pump();

    expect(controller.cinemaMode, isFalse,
        reason: 'the full-screen session must give the window back');
    expect(controller.timerMinimized, isTrue,
        reason: 'the session shrinks to the floating pill, it does not stop');
    expect(controller.activeTimerRunning, isTrue,
        reason: 'navigating must never end the session');
  });

  testWidgets('tapping another destination leaves the full-screen session',
      (tester) async {
    startFullScreenSession();
    await pumpShell(tester);

    await tester.tap(sidebarLabel('الجورنال'));
    await tester.pump();

    expect(controller.cinemaMode, isFalse);
    expect(controller.tabIndex, isNot(0));
    expect(controller.activeTimerRunning, isTrue);
  });

  testWidgets('with no session running a repeat tap on the current tab is a no-op',
      (tester) async {
    controller.setTab(0);
    await pumpShell(tester);

    await tester.tap(sidebarLabel('الرئيسية'));
    await tester.pump();

    expect(controller.tabIndex, 0);
    expect(controller.cinemaMode, isFalse);
    expect(controller.timerMinimized, isFalse);
  });
}
