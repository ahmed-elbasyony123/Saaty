import 'package:flutter/material.dart';

import 'desktop_tokens.dart';

/// Builds the shell [ThemeData] for one brightness.
///
/// [accent] is the user's chosen accent from Settings, already resolved for
/// this brightness. When it is null the palette's own accent is used, so an
/// untouched install renders exactly the spec tokens.
ThemeData buildDesktopTheme({
  required Brightness brightness,
  SaatyAccent? accent,
}) {
  final base = SaatyPalette.of(brightness);
  final palette = accent == null ? base : base.withAccent(accent);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: palette.accent,
    onPrimary: palette.accentOn,
    secondary: palette.accent,
    onSecondary: palette.accentOn,
    surface: palette.card,
    onSurface: palette.inkPrimary,
    surfaceContainerHighest: palette.sidebar,
    onSurfaceVariant: palette.inkSecondary,
    outline: palette.border,
    outlineVariant: palette.border,
    error: const Color(0xFFDC2626),
    onError: Colors.white,
  );

  final hairline = BorderSide(
    color: palette.border,
    width: SaatyShape.hairline,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: SaatyType.family,
    scaffoldBackgroundColor: palette.canvas,
    canvasColor: palette.canvas,
    visualDensity: SaatyShape.density,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: palette.hover,
    dividerTheme: DividerThemeData(
      color: palette.border,
      thickness: SaatyShape.hairline,
      space: SaatyShape.hairline,
    ),
    cardTheme: CardThemeData(
      color: palette.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
        side: hairline,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
        side: hairline,
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: palette.inkSecondary,
      textColor: palette.inkPrimary,
      dense: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
        ),
        textStyle: TextStyle(
          fontFamily: SaatyType.family,
          fontWeight: SaatyType.label,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        side: hairline,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
        ),
        textStyle: TextStyle(
          fontFamily: SaatyType.family,
          fontWeight: SaatyType.label,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: TextStyle(
          fontFamily: SaatyType.family,
          fontWeight: SaatyType.label,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      labelStyle: SaatyType.bodyStyle(
        palette.inkSecondary,
        size: 14,
      ).copyWith(height: 1.2),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((states) {
        final color = states.contains(WidgetState.focused)
            ? palette.accent
            : palette.inkSecondary;
        return SaatyType.labelStyle(color, size: 13).copyWith(height: 1.15);
      }),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
        borderSide: hairline,
        gapPadding: 6,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
        borderSide: hairline,
        gapPadding: 6,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
        borderSide: BorderSide(
          color: palette.accent,
          width: 1.5,
        ),
        gapPadding: 6,
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered) ? 8 : 4,
      ),
      radius: const Radius.circular(4),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered)
            ? palette.inkTertiary
            : palette.border,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border, width: SaatyShape.hairline),
      ),
      textStyle: SaatyType.labelStyle(palette.inkSecondary, size: 12),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      showCloseIcon: true,
      dismissDirection: DismissDirection.down,
      elevation: 6,
      backgroundColor: brightness == Brightness.dark
          ? const Color(0xFF1E293B)
          : const Color(0xFF111827),
      contentTextStyle: SaatyType.bodyStyle(
        const Color(0xFFF8FAFC),
        size: 13.5,
      ).copyWith(fontWeight: FontWeight.w600),
      actionTextColor: const Color(0xFF2DD4BF),
      closeIconColor: const Color(0xFF94A3B8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: brightness == Brightness.dark
              ? const Color(0xFF334155)
              : const Color(0xFF1E293B),
          width: 1,
        ),
      ),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    textTheme: TextTheme(
      titleLarge: SaatyType.headingStyle(palette.inkPrimary, size: 20),
      titleMedium: SaatyType.headingStyle(palette.inkPrimary, size: 16),
      bodyLarge: SaatyType.bodyStyle(palette.inkSecondary, size: 15),
      bodyMedium: SaatyType.bodyStyle(palette.inkSecondary),
      bodySmall: SaatyType.bodyStyle(palette.inkTertiary, size: 12),
      labelLarge: SaatyType.labelStyle(palette.inkPrimary),
      labelSmall: SaatyType.labelStyle(palette.inkTertiary, size: 11),
    ),
  );
}

/// Scroll behaviour for the desktop shell: clamping physics (a Windows window
/// does not rubber-band) and scrollbars that thicken on hover.
class SaatyScrollBehavior extends MaterialScrollBehavior {
  const SaatyScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => Scrollbar(
    controller: details.controller,
    thickness: 6,
    radius: const Radius.circular(4),
    child: child,
  );
}

/// Exposes the active [SaatyPalette] to the shell without threading it through
/// every constructor.
class SaatyPaletteScope extends InheritedWidget {
  const SaatyPaletteScope({
    super.key,
    required this.palette,
    required this.metrics,
    required super.child,
  });

  final SaatyPalette palette;
  final SaatyMetrics metrics;

  static SaatyPalette paletteOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<SaatyPaletteScope>();
    if (scope != null) return scope.palette;

    // Preserve the active user-chosen accent on root-Navigator routes outside
    // MainShell's SaatyPaletteScope (e.g., sign-in screen, dialogs).
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final base = SaatyPalette.of(brightness);
    final table =
        brightness == Brightness.dark ? SaatyAccents.dark : SaatyAccents.light;
    final primary = theme.colorScheme.primary;
    for (final accent in table.values) {
      if (accent.graphical.toARGB32() == primary.toARGB32()) {
        return base.withAccent(accent);
      }
    }
    return base;
  }

  /// Null outside the desktop shell, so a screen can tell whether the shell is
  /// the thing laying it out.
  static SaatyMetrics? maybeMetricsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SaatyPaletteScope>()?.metrics;

  static SaatyMetrics metricsOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<SaatyPaletteScope>();
    return scope?.metrics ??
        SaatyMetrics.forWidth(MediaQuery.sizeOf(context).width);
  }

  @override
  bool updateShouldNotify(SaatyPaletteScope oldWidget) =>
      oldWidget.palette != palette || oldWidget.metrics != metrics;
}
