import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/app/auth_bootstrap_controller.dart';
import 'package:saaty_journal/app/main_shell.dart';
import 'package:saaty_journal/app/saaty_app.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_sidebar.dart';
import 'package:saaty_journal/widgets/desktop/desktop_title_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The window has one palette per brightness. The chrome (title bar, sidebar)
/// and the screens must all come from it, which is what broke when the app
/// built its own seeded ThemeData beside the shell's tokens.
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
      ),
    );
    await controller.updateSettings(
      controller.settings.copyWith(tourDone: true),
    );
  });

  tearDown(() => controller.dispose());

  Future<void> pumpAt(WidgetTester tester, Brightness brightness) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildDesktopTheme(brightness: brightness),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MainShell(controller: controller),
        ),
      ),
    );
    await tester.pump();
  }

  Color? surfaceOf(WidgetTester tester, Finder root) {
    final container = tester.widget<Container>(
      find
          .descendant(of: root, matching: find.byType(Container))
          .first,
    );
    return (container.decoration as BoxDecoration?)?.color;
  }

  for (final brightness in Brightness.values) {
    testWidgets('every chrome surface comes from the $brightness palette',
        (tester) async {
      await pumpAt(tester, brightness);
      final palette = SaatyPalette.of(brightness);

      expect(surfaceOf(tester, find.byType(DesktopTitleBar)), palette.canvas,
          reason: 'the title bar must not take the other theme\'s tokens');

      final panel = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(DesktopSidebar),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((panel.decoration as BoxDecoration).color, palette.sidebar,
          reason: 'the sidebar panel follows the active theme');
    });
  }

  testWidgets('SaatyApp builds its light theme from the same tokens',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await controller.updateSettings(
      controller.settings.copyWith(tourDone: true, onboardingDone: true),
    );
    final authBootstrap = AuthBootstrapController(
      config: null,
      reachabilityProbe: () async => true,
    );
    addTearDown(authBootstrap.dispose);

    await tester.pumpWidget(
      SaatyApp(
        dependencies: controller.dependencies,
        controller: controller,
        authBootstrap: authBootstrap,
        autoInitController: false,
        attachPlatformLinks: false,
      ),
    );
    await tester.pump();

    // The app's own themes are the token themes: one palette for the whole
    // window, not a seeded one beside the shell's tokens.
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.scaffoldBackgroundColor, SaatyPalette.light.canvas);
    expect(app.theme!.colorScheme.surface, SaatyPalette.light.card);
    expect(app.darkTheme!.scaffoldBackgroundColor, SaatyPalette.dark.canvas);
    expect(app.darkTheme!.colorScheme.surface, SaatyPalette.dark.card);
  });

  testWidgets('the theme the shell renders under is the token theme',
      (tester) async {
    await pumpAt(tester, Brightness.light);
    final context = tester.element(find.byType(DesktopTitleBar));
    expect(Theme.of(context).brightness, Brightness.light);
    expect(Theme.of(context).scaffoldBackgroundColor,
        SaatyPalette.light.canvas);
  });
}
