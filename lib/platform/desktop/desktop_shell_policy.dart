import '../desktop_shell.dart';

/// One display's usable area, in the same coordinate space the window manager
/// reports window positions in.
class DisplayWorkArea {
  const DisplayWorkArea({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final double x;
  final double y;
  final double width;
  final double height;

  double get right => x + width;
  double get bottom => y + height;
}

/// What closing the window does.
enum DesktopCloseAction { minimizeToTray, quit }

/// The launch flags Saaty understands on desktop.
class DesktopLaunchArgs {
  const DesktopLaunchArgs({this.minimized = false, this.quit = false});

  /// Start hidden in the tray. Passed by the startup entry so an auto-start
  /// does not throw a window in the user's face.
  final bool minimized;

  /// Ask a running instance to shut down, so an installer or an upgrade can
  /// replace the binary of a tray-hidden app.
  final bool quit;

  static DesktopLaunchArgs parse(List<String> args) {
    var minimized = false;
    var quit = false;
    for (final arg in args) {
      final flag = arg.trim().toLowerCase();
      if (flag == '--minimized' || flag == '-minimized') minimized = true;
      if (flag == '--quit' || flag == '-quit') quit = true;
    }
    return DesktopLaunchArgs(minimized: minimized, quit: quit);
  }
}

/// Pure decisions for the desktop shell, so the window rules can be tested
/// without a window manager.
class DesktopShellPolicy {
  const DesktopShellPolicy._();

  static const double defaultWidth = 1120;
  static const double defaultHeight = 760;
  static const double minWidth = 860;
  static const double minHeight = 620;

  /// The bounds a window should open at.
  ///
  /// A saved position is kept only while a connected display can hold the
  /// window: monitors get unplugged, and a window restored onto a display that
  /// is gone is a window the user cannot reach. Anything that does not fit is
  /// pulled back inside the display, and the minimum size is enforced because a
  /// smaller window than the layout supports is unusable.
  static WindowBounds resolve({
    WindowBounds? saved,
    required List<DisplayWorkArea> workAreas,
  }) {
    if (workAreas.isEmpty) {
      return const WindowBounds(
        x: 0,
        y: 0,
        width: defaultWidth,
        height: defaultHeight,
      );
    }
    final primary = workAreas.first;
    if (saved == null) return _centered(primary);

    final target = _bestArea(saved, workAreas);
    if (target == null) return _centered(primary);

    final width = saved.width.clamp(
      _minWidthFor(target),
      target.width,
    ).toDouble();
    final height = saved.height.clamp(
      _minHeightFor(target),
      target.height,
    ).toDouble();
    final x = saved.x.clamp(target.x, target.right - width).toDouble();
    final y = saved.y.clamp(target.y, target.bottom - height).toDouble();
    return WindowBounds(x: x, y: y, width: width, height: height);
  }

  /// The display a saved window belongs on: the one it overlaps most.
  ///
  /// Returns null when the window does not touch any connected display, which
  /// is what a disconnected monitor looks like.
  static DisplayWorkArea? _bestArea(
    WindowBounds saved,
    List<DisplayWorkArea> workAreas,
  ) {
    DisplayWorkArea? best;
    var bestOverlap = 0.0;
    for (final area in workAreas) {
      final overlapWidth =
          _min(saved.x + saved.width, area.right) - _max(saved.x, area.x);
      final overlapHeight =
          _min(saved.y + saved.height, area.bottom) - _max(saved.y, area.y);
      if (overlapWidth <= 0 || overlapHeight <= 0) continue;
      final overlap = overlapWidth * overlapHeight;
      if (overlap > bestOverlap) {
        bestOverlap = overlap;
        best = area;
      }
    }
    return best;
  }

  static WindowBounds _centered(DisplayWorkArea area) {
    final width = defaultWidth.clamp(_minWidthFor(area), area.width).toDouble();
    final height =
        defaultHeight.clamp(_minHeightFor(area), area.height).toDouble();
    return WindowBounds(
      x: area.x + (area.width - width) / 2,
      y: area.y + (area.height - height) / 2,
      width: width,
      height: height,
    );
  }

  /// The minimum only applies while the display can actually hold it: a small
  /// screen must not force a window wider than the screen.
  static double _minWidthFor(DisplayWorkArea area) =>
      minWidth < area.width ? minWidth : area.width;

  static double _minHeightFor(DisplayWorkArea area) =>
      minHeight < area.height ? minHeight : area.height;

  static double _min(double a, double b) => a < b ? a : b;
  static double _max(double a, double b) => a > b ? a : b;

  /// What the close button does.
  ///
  /// Close-to-tray is the default because the app's whole point is a timer that
  /// keeps running; a user who turned it off gets a real quit.
  static DesktopCloseAction closeAction({
    required bool closeToTrayEnabled,
  }) =>
      closeToTrayEnabled
          ? DesktopCloseAction.minimizeToTray
          : DesktopCloseAction.quit;

  /// The one-time notice that explains where the window went. Shown once, ever:
  /// a user who dismissed it does not need to be told again.
  static bool shouldShowCloseToTrayNotice({
    required bool closeToTrayEnabled,
    required bool noticeAlreadyShown,
  }) =>
      closeToTrayEnabled && !noticeAlreadyShown;

  /// The tray tooltip. It carries the countdown instead of the window title:
  /// writing to the title would show up in the taskbar and in Alt-Tab.
  static String trayTooltip({
    required bool timerRunning,
    required int remainingSeconds,
    String? taskText,
    bool countdownEnabled = true,
  }) {
    final task = (taskText ?? '').trim();
    final taskPart = task.isEmpty ? '' : ' • $task';
    if (!timerRunning) return 'ساعتي • جاهز$taskPart';
    // The countdown is a preference, not a fact of the tray (#32): a user who
    // turned it off still gets a live tooltip, just without the clock.
    if (!countdownEnabled) return 'ساعتي • جاري التركيز$taskPart';
    final safe = remainingSeconds < 0 ? 0 : remainingSeconds;
    final minutes = (safe ~/ 60).toString().padLeft(2, '0');
    final seconds = (safe % 60).toString().padLeft(2, '0');
    return 'ساعتي • $minutes:$seconds متبقي$taskPart';
  }
}
