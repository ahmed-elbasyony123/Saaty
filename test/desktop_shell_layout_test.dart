import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/main_shell.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/settings_screen.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_sidebar.dart';
import 'package:saaty_journal/widgets/desktop/desktop_title_bar.dart';
import 'package:saaty_journal/widgets/startup_skeleton.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The shell's window composition, which is what Ahmed's screenshots were
/// about: the content filling the window, the sidebar next to it with a gutter,
/// the composition centred, and the app's own title bar instead of the frame.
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
    await controller.updateSettings(
      controller.settings.copyWith(tourDone: true),
    );
  });

  tearDown(() => controller.dispose());

  Future<void> pumpAt(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // The app runs Arabic, so the shell is laid out RTL: the sidebar is on the
    // right and the content area is everything left of it.
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MainShell(controller: controller),
        ),
      ),
    );
    await tester.pump();
  }

  Rect contentRect(WidgetTester tester) =>
      tester.getRect(find.byType(StartupSkeleton));

  testWidgets('a desktop window draws the title bar and no mobile AppBar',
      (tester) async {
    await pumpAt(tester, const Size(1400, 900));

    expect(find.byType(DesktopTitleBar), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
    // 38 px strip across the whole window, above everything else.
    final bar = tester.getRect(find.byType(DesktopTitleBar));
    expect(bar.height, SaatyShape.titleBarHeight);
    expect(bar.width, 1400);
    expect(bar.top, 0);
  });

  testWidgets('the content fills the window instead of a 632 px mobile column',
      (tester) async {
    await pumpAt(tester, const Size(1400, 900));

    final content = contentRect(tester);
    // 1400 - 2 * 12 window inset - 240 sidebar panel - 24 gap.
    expect(content.width, closeTo(1400 - 24 - 240 - 24, 1));
    expect(content.width, greaterThan(760));
  });

  testWidgets('above 1280 the column stops growing and stays centred',
      (tester) async {
    await pumpAt(tester, const Size(1600, 1000));

    final content = contentRect(tester);
    expect(content.width, closeTo(SaatyMetrics.forWidth(1600).contentMaxWidth, 1));

    final sidebar = tester.getRect(find.byType(DesktopSidebar));
    // The content area is everything left of the sidebar in RTL, minus the
    // window inset on the left and the gap on the right.
    final areaLeft = SaatyMetrics.sidebarInset;
    final areaRight = sidebar.left - SaatyMetrics.contentGutter;
    expect(content.center.dx, closeTo((areaLeft + areaRight) / 2, 2));
  });

  testWidgets('one inset system: 12 px to the window on every side, 24 px between the panels',
      (tester) async {
    await pumpAt(tester, const Size(1400, 900));

    final bar = tester.getRect(find.byType(DesktopTitleBar));
    final sidebar = tester.getRect(find.byType(DesktopSidebar));
    final content = contentRect(tester);

    // The sidebar widget is the panel itself now, so its rect is the surface
    // the user sees.
    expect(sidebar.width, SaatyMetrics.sidebarExpandedWidth);
    // Right edge: the same inset as everywhere else.
    expect(1400 - sidebar.right, closeTo(SaatyMetrics.sidebarInset, 1));
    // Top and bottom: the same inset under the title bar and above the window
    // edge. This is what was missing before: the panel had 12 px above and
    // below it while the content had none.
    expect(sidebar.top - bar.bottom, closeTo(SaatyMetrics.sidebarInset, 1));
    expect(900 - sidebar.bottom, closeTo(SaatyMetrics.sidebarInset, 1));
    // The gap between the panel and the content, and the content's own margin
    // from the far window edge.
    expect(sidebar.left - content.right, closeTo(SaatyMetrics.contentGutter, 1));
    expect(content.left, closeTo(SaatyMetrics.sidebarInset, 1));
  });

  testWidgets('below 980 px the sidebar collapses but the shell keeps its shape',
      (tester) async {
    await pumpAt(tester, const Size(900, 800));

    final sidebar = tester.getRect(find.byType(DesktopSidebar));
    expect(sidebar.width, SaatyMetrics.sidebarCollapsedWidth);
    expect(
      find.descendant(
        of: find.byType(DesktopSidebar),
        matching: find.text('الرئيسية'),
      ),
      findsNothing,
    );
    final content = contentRect(tester);
    expect(content.width, closeTo(900 - 24 - 72 - 24, 1));
  });

  // The settings pane renders inside the shell on desktop (#32), so it is not
  // a route with a back button: a sidebar tap has to close it. It used to
  // change the tab underneath while the pane stayed on screen, which read as
  // a dead sidebar and left ending the app as the only way out.
  testWidgets('a tab tap closes the desktop settings pane instead of trapping the user',
      (tester) async {
    await pumpAt(tester, const Size(1400, 900));

    await tester.tap(find.text('الإعدادات'));
    await tester.pump();
    expect(find.byType(SettingsScreen), findsOneWidget,
        reason: 'the settings pane opens inside the shell');

    await tester.tap(
      find.descendant(
        of: find.byType(DesktopSidebar),
        matching: find.text('الرئيسية'),
      ),
    );
    await tester.pump();

    expect(find.byType(SettingsScreen), findsNothing,
        reason: 'tapping a destination must leave settings, not sit behind it');
    expect(find.byType(StartupSkeleton), findsOneWidget,
        reason: 'and the destination it tapped is what renders');
  });
}
