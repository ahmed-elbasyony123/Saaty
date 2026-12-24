import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';

/// Hosts a screen the way the desktop shell does: inside the palette scope,
/// inside the content column the shell caps at [SaatyMetrics.contentMaxWidth].
Widget desktopHost(Widget child) {
  final metrics = SaatyMetrics.forWidth(1400);
  return MaterialApp(
    theme: buildDesktopTheme(brightness: Brightness.dark),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: SaatyPaletteScope(
        palette: SaatyPalette.dark,
        metrics: metrics,
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: metrics.contentMaxWidth, child: child),
          ),
        ),
      ),
    ),
  );
}

void useDesktopWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}
