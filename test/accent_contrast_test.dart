import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';

/// The accent system is only worth having if the numbers hold, so every claim
/// in the token comments is measured here from the constants themselves: WCAG
/// 2.1 relative luminance, the same formula a checker uses.
double _channel(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color color) =>
    0.2126 * _channel(color.r) +
    0.7152 * _channel(color.g) +
    0.0722 * _channel(color.b);

double contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

String hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

void main() {
  group('accent pairs', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final palette = SaatyPalette.of(brightness);
      final name = brightness == Brightness.dark ? 'dark' : 'light';

      test('every $name accent is readable as a shape, a label and text', () {
        for (final key in SaatyAccents.keys) {
          final accent = SaatyAccents.resolve(key, brightness);
          expect(
            contrast(accent.graphical, palette.canvas),
            greaterThanOrEqualTo(3.0),
            reason: '$key on the $name canvas is the progress arc',
          );
          expect(
            contrast(accent.on, accent.graphical),
            greaterThanOrEqualTo(4.5),
            reason: '$key on a filled $name button is a label',
          );
          expect(
            contrast(accent.text, palette.canvas),
            greaterThanOrEqualTo(4.5),
            reason: '$key as $name text needs the text ratio',
          );
        }
      });
    }

    test('the default teal is the palette accent in both themes', () {
      expect(SaatyPalette.light.accent, SaatyAccents.light['teal']!.graphical);
      expect(SaatyPalette.dark.accent, SaatyAccents.dark['teal']!.graphical);
      expect(SaatyPalette.light.accentOn, SaatyAccents.light['teal']!.on);
      expect(SaatyPalette.dark.accentOn, SaatyAccents.dark['teal']!.on);
    });

    test('an unknown key falls back to teal rather than throwing', () {
      expect(
        SaatyAccents.resolve('chartreuse', Brightness.dark),
        SaatyAccents.dark['teal'],
      );
    });

    test('the ten stored keys are unchanged', () {
      expect(SaatyAccents.keys, [
        'teal',
        'indigo',
        'ocean',
        'sunset',
        'crimson',
        'forest',
        'rose',
        'amber',
        'midnight',
        'royal',
      ]);
      expect(SaatyAccents.light.keys.toSet(), SaatyAccents.keys.toSet());
      expect(SaatyAccents.dark.keys.toSet(), SaatyAccents.keys.toSet());
    });

    test('the three accents that vanished on navy now clear 3:1', () {
      // The whole reason for the pairs: these were 1.72, 2.56 and 2.84.
      for (final key in ['midnight', 'royal', 'indigo']) {
        expect(
          contrast(
            SaatyAccents.resolve(key, Brightness.dark).graphical,
            SaatyPalette.dark.canvas,
          ),
          greaterThanOrEqualTo(3.0),
          reason: key,
        );
      }
    });
  });

  group('track', () {
    test('the unfilled ring is visible in both themes', () {
      expect(
        contrast(SaatyPalette.light.track, SaatyPalette.light.canvas),
        greaterThanOrEqualTo(3.0),
      );
      expect(
        contrast(SaatyPalette.dark.track, SaatyPalette.dark.canvas),
        greaterThanOrEqualTo(3.0),
      );
      // The wash it replaced, composited the way Flutter paints it: ink at
      // 8 % over the canvas, which measured 1.18:1 and read as no track at all.
      Color over(Color ink, Color canvas, double alpha) => Color.from(
            alpha: 1,
            red: ink.r * alpha + canvas.r * (1 - alpha),
            green: ink.g * alpha + canvas.g * (1 - alpha),
            blue: ink.b * alpha + canvas.b * (1 - alpha),
          );
      expect(
        contrast(
          over(SaatyPalette.light.inkPrimary, SaatyPalette.light.canvas, 0.08),
          SaatyPalette.light.canvas,
        ),
        lessThan(1.3),
        reason: 'ink at 8 % was invisible against the canvas',
      );
    });
  });

  group('light surfaces', () {
    test('the sidebar and the border are the deeper stone', () {
      expect(SaatyPalette.light.sidebar, const Color(0xFFEAE7DE));
      expect(SaatyPalette.light.border, const Color(0xFFD8D3C6));
      expect(SaatyPalette.dark.sidebar, const Color(0xFF141E33));
      expect(SaatyPalette.dark.border, const Color(0xFF23334F));
    });

    test('the sidebar still reads as a surface, not as a border', () {
      final sidebar =
          contrast(SaatyPalette.light.sidebar, SaatyPalette.light.canvas);
      expect(sidebar, greaterThan(1.05));
      expect(sidebar, lessThan(1.3));
    });
  });

  test('the measured table', () {
    // Printed so the numbers in the pull request can be checked against the
    // code rather than trusted.
    final rows = <String>[];
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final palette = SaatyPalette.of(brightness);
      for (final key in SaatyAccents.keys) {
        final a = SaatyAccents.resolve(key, brightness);
        rows.add(
          '${brightness.name} $key ${hex(a.graphical)} '
          'vs canvas ${contrast(a.graphical, palette.canvas).toStringAsFixed(2)}'
          ' | on ${hex(a.on)} '
          '${contrast(a.on, a.graphical).toStringAsFixed(2)}'
          ' | text ${hex(a.text)} '
          '${contrast(a.text, palette.canvas).toStringAsFixed(2)}',
        );
      }
    }
    // ignore: avoid_print
    print(rows.join('\n'));
    expect(rows, hasLength(20));
  });
}
