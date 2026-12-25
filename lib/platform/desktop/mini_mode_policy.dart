import '../desktop_shell.dart';
import 'desktop_shell_policy.dart';

/// One Mini Mode window size, in logical pixels.
class MiniModeSize {
  const MiniModeSize(this.width, this.height);

  final double width;
  final double height;
}

/// The geometry rules for the single-window Mini Mode (#33).
///
/// Pure decisions, so the sizes and the clamping can be tested without a window
/// manager. The controller asks for a surface size and this file decides where
/// that surface goes: a mini window that lands half off a display is a window
/// the user cannot drag back.
class MiniModePolicy {
  const MiniModePolicy._();

  /// Card: the default style. A bold countdown, and a taller card for the
  /// check-in that replaces it.
  static const MiniModeSize cardTimer = MiniModeSize(320, 228);
  static const MiniModeSize cardCheckin = MiniModeSize(320, 376);

  /// Pill: a slim bar that expands into a drawer while the timer stays visible.
  static const MiniModeSize pillTimer = MiniModeSize(392, 72);
  static const MiniModeSize pillCheckin = MiniModeSize(392, 344);

  /// Dock: a vertical tabbed dock with a centred dial.
  static const MiniModeSize dockTimer = MiniModeSize(264, 368);
  static const MiniModeSize dockCheckin = MiniModeSize(304, 454);

  /// The PIN keypad needs room for four rows of keys and the dots above them.
  static const MiniModeSize lockGate = MiniModeSize(304, 372);

  /// The window size for [style] while [surface] is showing.
  static MiniModeSize sizeFor(MiniModeStyle style, MiniModeSurface surface) {
    if (surface == MiniModeSurface.locked) return lockGate;
    final checkin = surface == MiniModeSurface.checkin;
    return switch (style) {
      MiniModeStyle.card => checkin ? cardCheckin : cardTimer,
      MiniModeStyle.pill => checkin ? pillCheckin : pillTimer,
      MiniModeStyle.dock => checkin ? dockCheckin : dockTimer,
    };
  }

  /// The smallest window this style can be, which is its timer surface.
  ///
  /// The window manager refuses to go below the minimum, so it has to be the
  /// smallest surface rather than the largest; the larger ones are still
  /// reachable because a minimum is a floor, not a fixed size.
  static MiniModeSize minimumSizeFor(MiniModeStyle style) => switch (style) {
    MiniModeStyle.card => cardTimer,
    MiniModeStyle.pill => pillTimer,
    MiniModeStyle.dock => dockTimer,
  };

  /// Where a mini window of [size] should sit.
  ///
  /// It keeps the top-left corner the full window had, so the app appears to
  /// shrink in place instead of jumping to a corner of the screen, and is then
  /// pulled inside the display that held it. A window with no display under it
  /// (an unplugged monitor) lands at the top-right of the first display.
  static WindowBounds place({
    required WindowBounds? anchor,
    required List<DisplayWorkArea> workAreas,
    required MiniModeSize size,
  }) {
    if (workAreas.isEmpty) {
      return WindowBounds(
        x: anchor?.x ?? 0,
        y: anchor?.y ?? 0,
        width: size.width,
        height: size.height,
      );
    }
    final area = _areaFor(anchor, workAreas);
    final width = size.width < area.width ? size.width : area.width;
    final height = size.height < area.height ? size.height : area.height;
    if (anchor == null) {
      return WindowBounds(
        x: area.right - width,
        y: area.y,
        width: width,
        height: height,
      );
    }
    final x = _clamp(anchor.x, area.x, area.right - width);
    final y = _clamp(anchor.y, area.y, area.bottom - height);
    return WindowBounds(x: x, y: y, width: width, height: height);
  }

  /// The full-window bounds to go back to, clamped to the displays that are
  /// connected now. A monitor unplugged while the app was in Mini Mode must not
  /// leave Full Mode off-screen.
  static WindowBounds restoreBounds({
    required WindowBounds? saved,
    required List<DisplayWorkArea> workAreas,
  }) => DesktopShellPolicy.resolve(saved: saved, workAreas: workAreas);

  /// The display a window belongs on: the one holding its centre, else the
  /// display it overlaps most, else the first one.
  static DisplayWorkArea _areaFor(
    WindowBounds? bounds,
    List<DisplayWorkArea> workAreas,
  ) {
    if (bounds == null) return workAreas.first;
    final centreX = bounds.x + bounds.width / 2;
    final centreY = bounds.y + bounds.height / 2;
    for (final area in workAreas) {
      if (centreX >= area.x &&
          centreX <= area.right &&
          centreY >= area.y &&
          centreY <= area.bottom) {
        return area;
      }
    }
    DisplayWorkArea? best;
    var bestOverlap = 0.0;
    for (final area in workAreas) {
      final overlapWidth =
          _min(bounds.x + bounds.width, area.right) - _max(bounds.x, area.x);
      final overlapHeight =
          _min(bounds.y + bounds.height, area.bottom) - _max(bounds.y, area.y);
      if (overlapWidth <= 0 || overlapHeight <= 0) continue;
      final overlap = overlapWidth * overlapHeight;
      if (overlap > bestOverlap) {
        bestOverlap = overlap;
        best = area;
      }
    }
    return best ?? workAreas.first;
  }

  static double _clamp(double value, double low, double high) {
    if (high < low) return low;
    if (value < low) return low;
    if (value > high) return high;
    return value;
  }

  static double _min(double a, double b) => a < b ? a : b;
  static double _max(double a, double b) => a > b ? a : b;
}
