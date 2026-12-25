import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';

void main() {
  group('SaatyPalette', () {
    test('dark palette carries the spec tokens', () {
      const p = SaatyPalette.dark;
      expect(p.canvas, const Color(0xFF0F172A));
      expect(p.sidebar, const Color(0xFF141E33));
      expect(p.card, const Color(0xFF182337));
      expect(p.inkPrimary, const Color(0xFFF8FAFC));
      expect(p.inkSecondary, const Color(0xFFCBD5E1));
      expect(p.inkTertiary, const Color(0xFF8FA0B8));
      expect(p.accent, const Color(0xFF14B8A6));
      expect(p.border, const Color(0xFF23334F));
    });

    test('light palette carries the spec tokens', () {
      const p = SaatyPalette.light;
      expect(p.canvas, const Color(0xFFF6F5F1));
      expect(p.sidebar, const Color(0xFFEAE7DE));
      expect(p.card, const Color(0xFFFFFFFF));
      expect(p.inkPrimary, const Color(0xFF0B1220));
      expect(p.inkSecondary, const Color(0xFF263449));
      expect(p.inkTertiary, const Color(0xFF4B596E));
      expect(p.accent, const Color(0xFF0F766E));
    });

    test('dark and light are high contrast in opposite directions', () {
      // The dark canvas is near black and the light canvas near white, so the
      // two themes never collapse toward the same grey.
      expect(SaatyPalette.dark.canvas.computeLuminance(), lessThan(0.02));
      expect(SaatyPalette.light.canvas.computeLuminance(), greaterThan(0.85));
      expect(
        SaatyPalette.dark.inkPrimary.computeLuminance(),
        greaterThan(SaatyPalette.dark.canvas.computeLuminance()),
      );
      expect(
        SaatyPalette.light.inkPrimary.computeLuminance(),
        lessThan(SaatyPalette.light.canvas.computeLuminance()),
      );
    });

    test('of() picks by brightness', () {
      expect(SaatyPalette.of(Brightness.dark), SaatyPalette.dark);
      expect(SaatyPalette.of(Brightness.light), SaatyPalette.light);
    });

    test('withAccent replaces only the accent', () {
      const accent = SaatyAccent(
        graphical: Color(0xFFAA3355),
        on: Color(0xFFFFFFFF),
        text: Color(0xFFAA3355),
      );
      final p = SaatyPalette.dark.withAccent(accent);
      expect(p.accent, const Color(0xFFAA3355));
      expect(p.accentOn, const Color(0xFFFFFFFF));
      expect(p.accentText, const Color(0xFFAA3355));
      expect(p.canvas, SaatyPalette.dark.canvas);
      expect(p.card, SaatyPalette.dark.card);
      expect(p.border, SaatyPalette.dark.border);
      expect(p == SaatyPalette.dark, isFalse);
    });
  });

  group('SaatyMetrics', () {
    test('narrow windows collapse the sidebar and sit at the low band', () {
      final m = SaatyMetrics.forWidth(900);
      expect(m.sidebarIconOnly, isTrue);
      expect(m.sidebarWidth, 72);
      expect(m.contentMaxWidth, 940);
      expect(m.timerRingSize, 200);
      expect(m.countdownFontSize, 40);
      expect(m.kpiFontSize, 22);
    });

    test('980 px is the first width that shows the full sidebar', () {
      expect(SaatyMetrics.forWidth(979.9).sidebarIconOnly, isTrue);
      final at = SaatyMetrics.forWidth(980);
      expect(at.sidebarIconOnly, isFalse);
      expect(at.sidebarWidth, 240);
      expect(at.contentMaxWidth, 940);
      expect(at.timerRingSize, 200);
    });

    test('1280 px and wider holds the maximum metrics', () {
      final at = SaatyMetrics.forWidth(1280);
      expect(at.contentMaxWidth, 1140);
      expect(at.timerRingSize, 260);
      expect(at.countdownFontSize, 60);
      expect(at.kpiFontSize, 28);
      expect(SaatyMetrics.forWidth(1920), at);
    });

    test('scaling is linear and continuous between 980 and 1280', () {
      final a = SaatyMetrics.forWidth(980);
      final mid = SaatyMetrics.forWidth(1130);
      final b = SaatyMetrics.forWidth(1280);

      expect(mid.contentMaxWidth, closeTo((a.contentMaxWidth + b.contentMaxWidth) / 2, 0.001));
      expect(mid.timerRingSize, closeTo((a.timerRingSize + b.timerRingSize) / 2, 0.001));
      expect(mid.countdownFontSize, closeTo((a.countdownFontSize + b.countdownFontSize) / 2, 0.001));
      expect(mid.kpiFontSize, closeTo((a.kpiFontSize + b.kpiFontSize) / 2, 0.001));

      // No jump just above the collapse threshold.
      final justAbove = SaatyMetrics.forWidth(980.5);
      expect(justAbove.contentMaxWidth, closeTo(940, 0.5));
    });

    test('a non-finite width falls back to the narrow band', () {
      expect(SaatyMetrics.forWidth(double.infinity), SaatyMetrics.forWidth(900));
    });

    test('tForWidth clamps outside the band', () {
      expect(SaatyMetrics.tForWidth(0), 0);
      expect(SaatyMetrics.tForWidth(980), 0);
      expect(SaatyMetrics.tForWidth(1130), 0.5);
      expect(SaatyMetrics.tForWidth(1280), 1);
      expect(SaatyMetrics.tForWidth(3000), 1);
    });
  });

  group('buildDesktopTheme', () {
    test('applies desktop density, no splash, and the palette surfaces', () {
      for (final brightness in Brightness.values) {
        final theme = buildDesktopTheme(brightness: brightness);
        final palette = SaatyPalette.of(brightness);

        expect(theme.visualDensity,
            const VisualDensity(horizontal: -1, vertical: -1));
        expect(theme.splashFactory, NoSplash.splashFactory);
        expect(theme.scaffoldBackgroundColor, palette.canvas);
        expect(theme.colorScheme.surface, palette.card);
        expect(theme.colorScheme.primary, palette.accent);
        expect(theme.colorScheme.brightness, brightness);
        expect(theme.textTheme.bodyMedium?.fontFamily, 'Cairo');
      }
    });

    test('cards and dialogs use a 14 px radius with a 1 px hairline', () {
      final theme = buildDesktopTheme(brightness: Brightness.dark);
      final palette = SaatyPalette.dark;

      final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(cardShape.borderRadius, BorderRadius.circular(14));
      expect(cardShape.side.width, 1);
      expect(cardShape.side.color, palette.border);
      expect(theme.cardTheme.elevation, 0);

      final dialogShape = theme.dialogTheme.shape! as RoundedRectangleBorder;
      expect(dialogShape.borderRadius, BorderRadius.circular(14));
      expect(dialogShape.side.width, 1);
    });

    test('a user accent overrides the palette accent only', () {
      const accent = SaatyAccent(
        graphical: Color(0xFF7C3AED),
        on: Color(0xFFFFFFFF),
        text: Color(0xFF6D28D9),
      );
      final theme = buildDesktopTheme(
        brightness: Brightness.light,
        accent: accent,
      );
      expect(theme.colorScheme.primary, accent.graphical);
      expect(theme.colorScheme.onPrimary, accent.on);
      expect(theme.scaffoldBackgroundColor, SaatyPalette.light.canvas);
      expect(theme.colorScheme.surface, SaatyPalette.light.card);
    });

    test('the scrollbar thickens on hover', () {
      final theme = buildDesktopTheme(brightness: Brightness.dark);
      final thickness = theme.scrollbarTheme.thickness!;
      expect(thickness.resolve({}), 4);
      expect(thickness.resolve({WidgetState.hovered}), 8);
    });

    testWidgets('the scroll behaviour clamps instead of bouncing',
        (tester) async {
      const behavior = SaatyScrollBehavior();
      late ScrollPhysics physics;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(builder: (context) {
            physics = behavior.getScrollPhysics(context);
            return const SizedBox();
          }),
        ),
      );
      expect(physics, isA<ClampingScrollPhysics>());
    });
  });

  group('SaatyType', () {
    test('clock digits are tabular and the heaviest weight', () {
      final style = SaatyType.clockStyle(const Color(0xFFF8FAFC), size: 32);
      expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(style.fontWeight, FontWeight.w800);
      expect(style.fontSize, 32);
      expect(style.fontFamily, 'Cairo');
    });

    test('weights follow the spec: 400-500 body, 600 labels, 700 headings', () {
      expect(SaatyType.body, FontWeight.w400);
      expect(SaatyType.bodyMedium, FontWeight.w500);
      expect(SaatyType.label, FontWeight.w600);
      expect(SaatyType.heading, FontWeight.w700);
    });
  });

  group('SaatyShape', () {
    test('carries the shell constants', () {
      expect(SaatyShape.titleBarHeight, 38);
      expect(SaatyShape.actionColumnWidth, 82);
      expect(SaatyShape.cardRadius, 14);
      expect(SaatyShape.rowRadius, 12);
      expect(SaatyShape.fadeDuration, const Duration(milliseconds: 150));
    });
  });

  group('SaatyPaletteScope', () {
    testWidgets('hands the palette and metrics down, and falls back without it',
        (tester) async {
      late SaatyPalette scopedPalette;
      late SaatyMetrics scopedMetrics;
      late SaatyPalette fallbackPalette;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(brightness: Brightness.dark),
          home: Builder(builder: (context) {
            fallbackPalette = SaatyPaletteScope.paletteOf(context);
            return SaatyPaletteScope(
              palette: SaatyPalette.light,
              metrics: SaatyMetrics.forWidth(1400),
              child: Builder(builder: (inner) {
                scopedPalette = SaatyPaletteScope.paletteOf(inner);
                scopedMetrics = SaatyPaletteScope.metricsOf(inner);
                return const SizedBox();
              }),
            );
          }),
        ),
      );

      expect(fallbackPalette, SaatyPalette.dark);
      expect(scopedPalette, SaatyPalette.light);
      expect(scopedMetrics.contentMaxWidth, 1140);
    });
  });
}
