import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/main_shell.dart';
import 'package:saaty_journal/platform/platform.dart';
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
    // 1400 - (240 panel + 12 inset) sidebar - 2 * 24 gutter.
    expect(content.width, closeTo(1400 - 252 - 48, 1));
    expect(content.width, greaterThan(760));
  });

  testWidgets('above 1280 the column stops growing and stays centred',
      (tester) async {
    await pumpAt(tester, const Size(1600, 1000));

    final content = contentRect(tester);
    expect(content.width, closeTo(SaatyMetrics.forWidth(1600).contentMaxWidth, 1));

    final sidebar = tester.getRect(find.byType(DesktopSidebar));
    // The content area is everything left of the sidebar in RTL.
    final areaCentre = sidebar.left / 2;
    expect(content.center.dx, closeTo(areaCentre, 2));
  });

  testWidgets('the sidebar sits next to the content with a gutter, not against the window edge',
      (tester) async {
    await pumpAt(tester, const Size(1400, 900));

    final sidebar = tester.getRect(find.byType(DesktopSidebar));
    final content = contentRect(tester);

    // RTL: the sidebar is on the right, flush with the window edge.
    expect(sidebar.right, closeTo(1400, 1));
    expect(sidebar.width, SaatyMetrics.sidebarExpandedWidth + SaatyMetrics.sidebarInset);
    // The gutter is real: 24 px between the sidebar panel and the column.
    expect(sidebar.left - content.right, closeTo(24, 1));
    // And no dead band on the far side of the content.
    expect(content.left, closeTo(24, 1));
  });

  testWidgets('below 980 px the sidebar collapses but the shell keeps its shape',
      (tester) async {
    await pumpAt(tester, const Size(900, 800));

    final sidebar = tester.getRect(find.byType(DesktopSidebar));
    expect(
      sidebar.width,
      SaatyMetrics.sidebarCollapsedWidth + SaatyMetrics.sidebarInset,
    );
    expect(
      find.descendant(
        of: find.byType(DesktopSidebar),
        matching: find.text('الرئيسية'),
      ),
      findsNothing,
    );
    final content = contentRect(tester);
    expect(content.width, closeTo(900 - (72 + 12) - 48, 1));
  });
}
