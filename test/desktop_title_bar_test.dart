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
  Size size = const Size(1280, 800),
}) {
  return MaterialApp(
    theme: buildDesktopTheme(brightness: brightness),
    home: Directionality(
      textDirection: direction,
      child: SaatyPaletteScope(
        palette: SaatyPalette.of(brightness),
        metrics: SaatyMetrics.forWidth(size.width),
        child: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(
            body: SizedBox(
              width: size.width,
              child: Column(children: [child]),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('is 38 px tall, on the canvas colour, with a hairline bottom',
      (tester) async {
    await tester.pumpWidget(_host(const DesktopTitleBar(title: 'الرئيسية')));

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
    expect(decoration.color, SaatyPalette.dark.canvas);
    final border = decoration.border! as Border;
    expect(border.bottom.width, 1);
    expect(border.bottom.color, SaatyPalette.dark.border);
  });

  testWidgets('app name and streak sit at the far right, the title centred',
      (tester) async {
    await tester.pumpWidget(
      _host(const DesktopTitleBar(title: 'الإحصائيات', streakDays: 12)),
    );

    final brand = tester.getCenter(find.text('ساعتي'));
    final streak = tester.getCenter(find.text('12 يوم'));
    final title = tester.getCenter(find.text('الإحصائيات'));

    // Right of everything else, in RTL.
    expect(brand.dx, greaterThan(title.dx));
    expect(streak.dx, lessThan(brand.dx));
    expect(streak.dx, greaterThan(title.dx));
    // The title is on the bar's own centre line, not the leftover space
    // between the controls and the brand.
    final bar = tester.getRect(find.byType(DesktopTitleBar));
    expect(title.dx, closeTo(bar.center.dx, 2));
  });

  testWidgets('caption controls mirror for RTL: close on the outer left edge',
      (tester) async {
    await tester.pumpWidget(_host(const DesktopTitleBar(title: 'الرئيسية')));

    final minimize = tester.getCenter(find.byIcon(Icons.remove));
    final maximize = tester.getCenter(find.byIcon(Icons.crop_square));
    final close = tester.getCenter(find.byIcon(Icons.close));
    final title = tester.getCenter(find.text('الرئيسية'));

    // An Arabic Windows puts close on the outer (left) edge, then maximize,
    // then minimize.
    expect(close.dx, lessThan(maximize.dx));
    expect(maximize.dx, lessThan(minimize.dx));
    expect(minimize.dx, lessThan(title.dx));
    expect(close.dx, lessThan(60));
  });

  testWidgets('no second header: no logo, Mini Mode, sync or AppBar',
      (tester) async {
    await tester.pumpWidget(
      _host(const DesktopTitleBar(title: 'الرئيسية', streakDays: 3)),
    );

    expect(find.byType(AppBar), findsNothing);
    expect(find.byIcon(Icons.picture_in_picture_alt), findsNothing);
    expect(find.byIcon(Icons.cloud_sync), findsNothing);
    expect(find.byIcon(Icons.cloud_done), findsNothing);
    expect(find.byIcon(Icons.cloud_outlined), findsNothing);
  });

  testWidgets('hides the streak when there is none', (tester) async {
    await tester.pumpWidget(_host(const DesktopTitleBar(title: 'الرئيسية')));
    expect(find.byIcon(Icons.local_fire_department), findsNothing);
  });

  testWidgets('each caption control calls back once', (tester) async {
    var minimized = 0;
    var maximized = 0;
    var closed = 0;

    await tester.pumpWidget(_host(DesktopTitleBar(
      title: 'الرئيسية',
      onMinimize: () => minimized++,
      onMaximizeToggle: () => maximized++,
      onClose: () => closed++,
    )));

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
    await tester.pumpWidget(_host(const DesktopTitleBar(title: 'الرئيسية')));
    expect(find.byIcon(Icons.crop_square), findsOneWidget);
    expect(find.byTooltip(DesktopTitleBar.maximizeTooltip), findsOneWidget);

    await tester.pumpWidget(
      _host(const DesktopTitleBar(title: 'الرئيسية', isMaximized: true)),
    );
    expect(find.byIcon(Icons.filter_none), findsOneWidget);
    expect(find.byTooltip(DesktopTitleBar.restoreTooltip), findsOneWidget);
  });

  testWidgets('close turns red on hover', (tester) async {
    await tester.pumpWidget(_host(const DesktopTitleBar(title: 'الرئيسية')));

    final closeButton = find.ancestor(
      of: find.byIcon(Icons.close),
      matching: find.byType(Material),
    );
    Color? colorOf() => tester.widget<Material>(closeButton.first).color;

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
    await tester.pumpWidget(
      _host(DesktopTitleBar(title: 'الرئيسية', onDragStart: () => drags++)),
    );

    await tester.drag(find.text('الرئيسية'), const Offset(120, 0));
    await tester.pump(const Duration(seconds: 1));

    expect(drags, 1);
  });

  testWidgets('double-click toggles maximize', (tester) async {
    var maximized = 0;
    await tester.pumpWidget(_host(DesktopTitleBar(
      title: 'الرئيسية',
      onMaximizeToggle: () => maximized++,
    )));

    final title = find.text('الرئيسية');
    await tester.tap(title);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(title);
    await tester.pump(const Duration(milliseconds: 500));

    expect(maximized, 1);
    await tester.pump(const Duration(seconds: 1));
  });
}
