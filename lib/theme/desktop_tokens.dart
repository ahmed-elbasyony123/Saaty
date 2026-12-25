import 'package:flutter/material.dart';

/// Root-level colour tokens for the Windows desktop shell.
///
/// The palettes are fixed rather than seeded so that the two themes stay
/// high-contrast in both directions: the dark canvas is close to black and the
/// light canvas is a warm paper, and neither drifts when the accent changes.
/// A user-chosen accent from Settings overrides [accent] only.
@immutable
class SaatyPalette {
  const SaatyPalette({
    required this.canvas,
    required this.sidebar,
    required this.card,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.accent,
    required this.accentOn,
    required this.accentText,
    required this.track,
    required this.border,
    required this.hover,
    required this.pressed,
  });

  /// Window background behind the content column.
  final Color canvas;

  /// Sidebar surface.
  final Color sidebar;

  /// Card and row surface.
  final Color card;

  /// Headings, KPI values, active labels.
  final Color inkPrimary;

  /// Body copy.
  final Color inkSecondary;

  /// Muted labels, captions, disabled text.
  final Color inkTertiary;

  /// Selection, active tab indicator, focus ring, progress arc.
  ///
  /// This is the *graphical* accent: it is drawn, never written. It holds 3:1
  /// against [canvas] in both themes for every one of the ten choices.
  final Color accent;

  /// The ink that sits on a filled [accent] surface, such as a primary button
  /// label. Holds 4.5:1 against [accent] in both themes for all ten choices.
  final Color accentOn;

  /// [accent] when it is used as text on [canvas], where 4.5:1 is required.
  ///
  /// For most choices this is the same hex as [accent]; for the brighter ones
  /// it is a darker step that keeps the same hue.
  final Color accentText;

  /// The unfilled part of a progress ring. Holds 3:1 against [canvas] so the
  /// remaining time is actually visible, unlike the 8 % ink wash it replaced.
  final Color track;

  /// One-pixel hairline between surfaces.
  final Color border;

  /// Hover wash for interactive rows.
  final Color hover;

  /// Pressed wash for interactive rows.
  final Color pressed;

  static const SaatyPalette dark = SaatyPalette(
    canvas: Color(0xFF0F172A),
    sidebar: Color(0xFF141E33),
    card: Color(0xFF182337),
    inkPrimary: Color(0xFFF8FAFC),
    inkSecondary: Color(0xFFCBD5E1),
    inkTertiary: Color(0xFF8FA0B8),
    accent: Color(0xFF14B8A6),
    accentOn: Color(0xFF0B1220),
    accentText: Color(0xFF14B8A6),
    track: Color(0xFF516597),
    border: Color(0xFF23334F),
    hover: Color(0xFF1B2740),
    pressed: Color(0xFF22314D),
  );

  static const SaatyPalette light = SaatyPalette(
    canvas: Color(0xFFF6F5F1),
    sidebar: Color(0xFFEAE7DE),
    card: Color(0xFFFFFFFF),
    inkPrimary: Color(0xFF0B1220),
    inkSecondary: Color(0xFF263449),
    inkTertiary: Color(0xFF4B596E),
    accent: Color(0xFF0F766E),
    accentOn: Color(0xFFFFFFFF),
    accentText: Color(0xFF0F766E),
    track: Color(0xFF918B7B),
    border: Color(0xFFD8D3C6),
    hover: Color(0xFFEAE7DF),
    pressed: Color(0xFFE0DCD2),
  );

  static SaatyPalette of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// Returns a copy with the accent replaced, keeping every other token.
  ///
  /// The three accent roles move together: the arc colour, the label that sits
  /// on it, and the text step are one choice, resolved per brightness.
  SaatyPalette withAccent(SaatyAccent value) => SaatyPalette(
        canvas: canvas,
        sidebar: sidebar,
        card: card,
        inkPrimary: inkPrimary,
        inkSecondary: inkSecondary,
        inkTertiary: inkTertiary,
        accent: value.graphical,
        accentOn: value.on,
        accentText: value.text,
        track: track,
        border: border,
        hover: hover,
        pressed: pressed,
      );

  @override
  bool operator ==(Object other) =>
      other is SaatyPalette &&
      other.canvas == canvas &&
      other.sidebar == sidebar &&
      other.card == card &&
      other.inkPrimary == inkPrimary &&
      other.inkSecondary == inkSecondary &&
      other.inkTertiary == inkTertiary &&
      other.accent == accent &&
      other.accentOn == accentOn &&
      other.accentText == accentText &&
      other.track == track &&
      other.border == border &&
      other.hover == hover &&
      other.pressed == pressed;

  @override
  int get hashCode => Object.hash(canvas, sidebar, card, inkPrimary,
      inkSecondary, inkTertiary, accent, accentOn, accentText, track, border,
      hover, pressed);
}

/// One accent choice, resolved for one brightness.
///
/// Every accent carries three roles, because one hex cannot serve all three: a
/// hex dark enough to read as text on a light canvas is too dark to read as an
/// arc on a dark one. The ten keys are the stored `themeColorKey` values and
/// never change; only the colours behind them do.
@immutable
class SaatyAccent {
  const SaatyAccent({
    required this.graphical,
    required this.on,
    required this.text,
  });

  /// Arc, active indicator, focus ring. At least 3:1 against the canvas.
  final Color graphical;

  /// Label ink on a filled [graphical] surface. At least 4.5:1 against it.
  final Color on;

  /// The accent as text on the canvas. At least 4.5:1 against it.
  final Color text;

  @override
  bool operator ==(Object other) =>
      other is SaatyAccent &&
      other.graphical == graphical &&
      other.on == on &&
      other.text == text;

  @override
  int get hashCode => Object.hash(graphical, on, text);
}

/// The ten stored accent keys, each with a light and a dark resolution.
///
/// The dark values are one step brighter than the light ones, which is what
/// keeps midnight, royal and indigo from disappearing on the navy canvas: the
/// light hexes were 1.72:1, 2.56:1 and 2.84:1 there, all below the 3:1 a
/// graphical element needs.
abstract final class SaatyAccents {
  /// Stored `themeColorKey` values. Order is the Settings order.
  static const List<String> keys = [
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
  ];

  static const Map<String, SaatyAccent> light = {
    'teal': SaatyAccent(
      graphical: Color(0xFF0F766E),
      on: Color(0xFFFFFFFF),
      text: Color(0xFF0F766E),
    ),
    'indigo': SaatyAccent(
      graphical: Color(0xFF4F46E5),
      on: Color(0xFFFFFFFF),
      text: Color(0xFF4F46E5),
    ),
    'ocean': SaatyAccent(
      graphical: Color(0xFF0284C7),
      on: Color(0xFF0B1220),
      text: Color(0xFF0369A1),
    ),
    'sunset': SaatyAccent(
      graphical: Color(0xFFEA580C),
      on: Color(0xFF0B1220),
      text: Color(0xFFC2410C),
    ),
    'crimson': SaatyAccent(
      graphical: Color(0xFFDC2626),
      on: Color(0xFFFFFFFF),
      text: Color(0xFFB91C1C),
    ),
    'forest': SaatyAccent(
      graphical: Color(0xFF15803D),
      on: Color(0xFFFFFFFF),
      text: Color(0xFF15803D),
    ),
    'rose': SaatyAccent(
      graphical: Color(0xFFDB2777),
      on: Color(0xFFFFFFFF),
      text: Color(0xFFBE185D),
    ),
    'amber': SaatyAccent(
      graphical: Color(0xFFB45309),
      on: Color(0xFFFFFFFF),
      text: Color(0xFFB45309),
    ),
    'midnight': SaatyAccent(
      graphical: Color(0xFF1E3A8A),
      on: Color(0xFFFFFFFF),
      text: Color(0xFF1E3A8A),
    ),
    'royal': SaatyAccent(
      graphical: Color(0xFF7E22CE),
      on: Color(0xFFFFFFFF),
      text: Color(0xFF7E22CE),
    ),
  };

  static const Map<String, SaatyAccent> dark = {
    'teal': SaatyAccent(
      graphical: Color(0xFF14B8A6),
      on: Color(0xFF0B1220),
      text: Color(0xFF14B8A6),
    ),
    'indigo': SaatyAccent(
      graphical: Color(0xFF818CF8),
      on: Color(0xFF0B1220),
      text: Color(0xFF818CF8),
    ),
    'ocean': SaatyAccent(
      graphical: Color(0xFF38BDF8),
      on: Color(0xFF0B1220),
      text: Color(0xFF38BDF8),
    ),
    'sunset': SaatyAccent(
      graphical: Color(0xFFFB923C),
      on: Color(0xFF0B1220),
      text: Color(0xFFFB923C),
    ),
    'crimson': SaatyAccent(
      graphical: Color(0xFFF87171),
      on: Color(0xFF0B1220),
      text: Color(0xFFF87171),
    ),
    'forest': SaatyAccent(
      graphical: Color(0xFF4ADE80),
      on: Color(0xFF0B1220),
      text: Color(0xFF4ADE80),
    ),
    'rose': SaatyAccent(
      graphical: Color(0xFFF472B6),
      on: Color(0xFF0B1220),
      text: Color(0xFFF472B6),
    ),
    'amber': SaatyAccent(
      graphical: Color(0xFFFBBF24),
      on: Color(0xFF0B1220),
      text: Color(0xFFFBBF24),
    ),
    'midnight': SaatyAccent(
      graphical: Color(0xFF60A5FA),
      on: Color(0xFF0B1220),
      text: Color(0xFF60A5FA),
    ),
    'royal': SaatyAccent(
      graphical: Color(0xFFC084FC),
      on: Color(0xFF0B1220),
      text: Color(0xFFC084FC),
    ),
  };

  /// The accent for [key] on [brightness]. An unknown key falls back to teal,
  /// which is the default an install starts on.
  static SaatyAccent resolve(String key, Brightness brightness) {
    final table = brightness == Brightness.dark ? dark : light;
    return table[key] ?? table['teal']!;
  }
}

/// Shared shape, density and motion tokens for the desktop shell.
abstract final class SaatyShape {
  /// Card radius. Rows use [rowRadius], the window chrome uses [chromeRadius].
  static const double cardRadius = 14;

  /// Compact row radius for list items and chips.
  static const double rowRadius = 12;

  /// Hairline border width, used for cards, the sidebar edge and inputs.
  static const double hairline = 1;

  /// Desktop density: every dense list and button shrinks by one step.
  static const VisualDensity density =
      VisualDensity(horizontal: -1, vertical: -1);

  /// Fade used when a shell surface swaps content.
  static const Duration fadeDuration = Duration(milliseconds: 150);

  /// Width of the fixed action column on Home and Journal rows.
  static const double actionColumnWidth = 82;

  /// Custom title bar height.
  static const double titleBarHeight = 38;

  /// Caption control hit target inside the title bar.
  static const Size captionButtonSize = Size(46, titleBarHeight);
}

/// Typography tokens. Cairo is bundled for offline use; the weights are fixed
/// so Arabic and Latin text keep the same rhythm across themes.
abstract final class SaatyType {
  static const String family = 'Cairo';

  static const FontWeight body = FontWeight.w400;
  static const FontWeight bodyMedium = FontWeight.w500;
  static const FontWeight label = FontWeight.w600;
  static const FontWeight heading = FontWeight.w700;
  static const FontWeight timerDigits = FontWeight.w800;

  /// Tabular figures keep a countdown from shifting width as digits change.
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static TextStyle bodyStyle(Color color, {double size = 13.5}) => TextStyle(
        fontFamily: family,
        fontWeight: body,
        fontSize: size,
        height: 1.45,
        color: color,
      );

  static TextStyle labelStyle(Color color, {double size = 13}) => TextStyle(
        fontFamily: family,
        fontWeight: label,
        fontSize: size,
        height: 1.3,
        color: color,
      );

  static TextStyle headingStyle(Color color, {double size = 20}) => TextStyle(
        fontFamily: family,
        fontWeight: heading,
        fontSize: size,
        height: 1.3,
        color: color,
      );

  /// Countdown digits: tabular, tight, and the heaviest weight in the app.
  static TextStyle clockStyle(
    Color color, {
    required double size,
    FontWeight weight = timerDigits,
  }) =>
      TextStyle(
        fontFamily: family,
        fontWeight: weight,
        fontSize: size,
        height: 1.1,
        letterSpacing: 0.5,
        color: color,
        fontFeatures: tabular,
      );
}

/// Responsive metrics derived from the window width.
///
/// Below [collapseBelow] the sidebar becomes icon-only and the content sits at
/// its narrow band. From there up to [wideAt] every size interpolates linearly
/// so resizing the window never jumps, and above [wideAt] it holds.
@immutable
class SaatyMetrics {
  const SaatyMetrics({
    required this.sidebarWidth,
    required this.sidebarIconOnly,
    required this.contentMaxWidth,
    required this.timerRingSize,
    required this.countdownFontSize,
    required this.kpiFontSize,
    required this.cardPadding,
    required this.slotPadding,
  });

  /// Window width at which the sidebar collapses to icons.
  static const double collapseBelow = 980;

  /// Window width at which every scaled metric reaches its maximum.
  static const double wideAt = 1280;

  static const double sidebarExpandedWidth = 240;
  static const double sidebarCollapsedWidth = 72;

  /// The sidebar floats as a rounded panel, inset this far from the window
  /// edge, with [contentGutter] between it and the content column.
  static const double sidebarInset = 12;

  /// Gutter between the sidebar panel and the content column.
  static const double contentGutter = 24;

  /// The content grid: 12 columns, [gridGutter] between them.
  static const int gridColumns = 12;
  static const double gridGutter = 24;

  final double sidebarWidth;
  final bool sidebarIconOnly;
  final double contentMaxWidth;
  final double timerRingSize;
  final double countdownFontSize;
  final double kpiFontSize;
  final double cardPadding;
  final double slotPadding;

  /// Progress from the narrow band (0) to the widest band (1).
  static double tForWidth(double width) {
    if (!width.isFinite || width <= collapseBelow) return 0;
    if (width >= wideAt) return 1;
    return (width - collapseBelow) / (wideAt - collapseBelow);
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  factory SaatyMetrics.forWidth(double width) {
    final t = tForWidth(width);
    final iconOnly = !(width.isFinite && width >= collapseBelow);
    return SaatyMetrics(
      sidebarWidth: iconOnly ? sidebarCollapsedWidth : sidebarExpandedWidth,
      sidebarIconOnly: iconOnly,
      contentMaxWidth: _lerp(940, 1140, t),
      // The timer is the hero of the home screen: a 260 px ring with 60 px
      // digits at full width, scaling down but never to body size.
      timerRingSize: _lerp(200, 260, t),
      countdownFontSize: _lerp(40, 60, t),
      kpiFontSize: _lerp(22, 28, t),
      cardPadding: _lerp(16, 22, t),
      slotPadding: _lerp(10, 14, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SaatyMetrics &&
      other.sidebarWidth == sidebarWidth &&
      other.sidebarIconOnly == sidebarIconOnly &&
      other.contentMaxWidth == contentMaxWidth &&
      other.timerRingSize == timerRingSize &&
      other.countdownFontSize == countdownFontSize &&
      other.kpiFontSize == kpiFontSize &&
      other.cardPadding == cardPadding &&
      other.slotPadding == slotPadding;

  @override
  int get hashCode => Object.hash(sidebarWidth, sidebarIconOnly,
      contentMaxWidth, timerRingSize, countdownFontSize, kpiFontSize,
      cardPadding, slotPadding);
}
