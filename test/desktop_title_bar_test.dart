import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_title_bar.dart';

Widget _host(
  Widget child, {
  Brightness brightness = Brightness.dark,
  TextDirection direction = TextDirection.rtl,
}) {
  return MaterialApp(
    theme: buildDesktopTheme(brightness: brightness),
    home: Directionality(
      textDirection: direction,
      child: SaatyPaletteScope(
        palette: SaatyPalette.of(brightness),
        metrics: SaatyMetrics.forWidth(1280),
        child: Scaffold(body: Column(children: [child])),
      ),
    ),
  );
}

void main() {
  testWidgets('is 38 px tall with a hairline bottom edge', (tester) async {
    await tester.pumpWidget(_host(
      const DesktopTitleBar(title: 'Focus'),
    ));

    final box = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(DesktopTitleBar),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(box.constraints?.maxHeight, 38);
    final decoration = box.decoration! as BoxDecoration;
    expect(decoration.color, SaatyPalette.dark.sidebar);
    final border = decoration.border! as Border;
    expect(border.bottom.width, 1);
    expect(border.bottom.color, SaatyPalette.dark.border);
  });

  testWidgets('shows the active screen title and the streak pill',
      (tester) async {
    await tester.pumpWidget(_host(
      const DesktopTitleBar(title: 'Focus', streakDays: 12),
    ));

    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.byIcon(Icons.local_fire_department), findsOneWidget);
  });

  testWidgets('hides the streak pill when there is no streak',
      (tester) async {
    await tester.pumpWidget(_host(
      const DesktopTitleBar(title: 'Focus'),
    ));
    expect(find.byIcon(Icons.local_fire_department), findsNothing);
  });

  testWidgets('the title bar has zero duplication: no logo, Mini Mode or sync',
      (tester) async {
    await tester.pumpWidget(_host(
      const DesktopTitleBar(title: 'Focus', streakDays: 3),
    ));

    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Saaty'), findsNothing);
    expect(find.byIcon(Icons.picture_in_picture_alt), findsNothing);
    expect(find.byIcon(Icons.cloud_sync), findsNothing);
    expect(find.byIcon(Icons.cloud_done), findsNothing);
  });

  testWidgets('caption controls sit far right in LTR order: minimize, maximize, close',
      (tester) async {
    await tester.pumpWidget(_host(
      const DesktopTitleBar(title: 'Focus'),
    ));

    final minimize = tester.getCenter(find.byIcon(Icons.remove));
    final maximize = tester.getCenter(find.byIcon(Icons.crop_square));
    final close = tester.getCenter(find.byIcon(Icons.close));

    expect(minimize.dx, lessThan(maximize.dx));
    expect(maximize.dx, lessThan(close.dx));
    // Far right of the bar, in the same order regardless of the app's RTL.
    expect(close.dx, greaterThan(tester.getCenter(find.text('Focus')).dx));
    expect(close.dx, greaterThan(700));
  });

  testWidgets('each caption control calls back once', (tester) async {
    var minimized = 0;
    var maximized = 0;
    var closed = 0;

    await tester.pumpWidget(_host(
      DesktopTitleBar(
        title: 'Focus',
        onMinimize: () => minimized++,
        onMaximizeToggle: () => maximized++,
        onClose: () => closed++,
      ),
    ));

    await tester.tap(find.byIcon(Icons.remove));
    await tester.tap(find.byIcon(Icons.crop_square));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();

    expect(minimized, 1);
    expect(maximized, 1);
    expect(closed, 1);
  });

  testWidgets('maximized state swaps the glyph and the tooltip',
      (tester) async {
    await tester.pumpWidget(_host(
      const DesktopTitleBar(title: 'Focus'),
    ));
    expect(find.byIcon(Icons.crop_square), findsOneWidget);
    expect(find.byTooltip(DesktopTitleBar.maximizeTooltip), findsOneWidget);

    await tester.pumpWidget(_host(
      const DesktopTitleBar(title: 'Focus', isMaximized: true),
    ));
    expect(find.byIcon(Icons.filter_none), findsOneWidget);
    expect(find.byTooltip(DesktopTitleBar.restoreTooltip), findsOneWidget);
  });

  testWidgets('close turns red on hover', (tester) async {
    await tester.pumpWidget(_host(
      const DesktopTitleBar(title: 'Focus'),
    ));

    final closeButton = find.ancestor(
      of: find.byIcon(Icons.close),
      matching: find.byType(Material),
    );
    Color? colorOf() =>
        tester.widget<Material>(closeButton.first).color;

    expect(colorOf(), Colors.transparent);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byIcon(Icons.close)));
    await tester.pump();

    expect(colorOf(), const Color(0xFFE81123));
    await mouse.removePointer();
  });

  testWidgets('a drag on the bar reports to the shell', (tester) async {
    var drags = 0;
    await tester.pumpWidget(_host(
      DesktopTitleBar(title: 'Focus', onDragStart: () => drags++),
    ));
    await tester.drag(find.text('Focus'), const Offset(120, 0));
    await tester.pump(const Duration(seconds: 1));
    expect(drags, 1);
  });

  testWidgets('double-click toggles maximize', (tester) async {
    var maximized = 0;

    await tester.pumpWidget(_host(
      DesktopTitleBar(
        title: 'Focus',
        onMaximizeToggle: () => maximized++,
      ),
    ));

    final title = find.text('Focus');
    await tester.tap(title);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(title);
    await tester.pump(const Duration(milliseconds: 500));
    expect(maximized, 1);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('light theme uses the light tokens', (tester) async {
    await tester.pumpWidget(_host(
      const DesktopTitleBar(title: 'Focus'),
      brightness: Brightness.light,
    ));

    final box = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(DesktopTitleBar),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((box.decoration! as BoxDecoration).color, SaatyPalette.light.sidebar);
  });
}
