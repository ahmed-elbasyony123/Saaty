/// Seam 3: Split desktop shell units (no monolithic DesktopShell God Object).
///
/// Android and web receive thin no-op adapters; Windows implements native
/// `window_manager`, `tray_manager`, `launch_at_startup`, and Mini Mode in #29/#33.

enum MiniModeStyle { card, pill, dock }

/// Which surface the mini window is showing. Each one has its own size, so the
/// controller resizes the window when the surface changes.
enum MiniModeSurface { timer, checkin, locked }

/// The saved `miniModeStyle` setting as the enum the shell uses. Unknown or
/// missing values fall back to the fresh-install default, `card`.
MiniModeStyle miniModeStyleFromKey(String? key) => switch (key) {
  'pill' => MiniModeStyle.pill,
  'dock' => MiniModeStyle.dock,
  _ => MiniModeStyle.card,
};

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

class WindowBounds {
  final double x;
  final double y;
  final double width;
  final double height;

  const WindowBounds({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });
}

abstract class WindowService {
  bool get isSupported;

  Future<void> initialize();
  Future<void> show();
  Future<void> hide();
  Future<void> focus();
  Future<void> minimize();
  Future<void> toggleMaximize();
  Future<void> setFullScreen(bool fullScreen) async {}
  Future<void> close();
  Future<void> setAlwaysOnTop(bool alwaysOnTop);
  Future<void> setSize({required double width, required double height});

  /// The window manager's floor for resizing. Mini Mode needs a floor the size
  /// of its smallest surface, which is far below the full window's minimum.
  Future<void> setMinimumSize({required double width, required double height});

  /// The usable area of every connected display, for clamping a window to the
  /// screen it belongs to.
  Future<List<DisplayWorkArea>> workAreas();
  Future<bool> isVisible();
  Future<bool> isMaximized();
  Future<WindowBounds?> getBounds();
  Future<void> restoreBounds(WindowBounds bounds);

  /// Registers what happens when the user clicks the close button. The shell
  /// decides there whether that means "hide to the tray" or "quit".
  void onCloseRequested(void Function() handler);

  /// Starts an OS window drag from the app's own title bar. A platform with no
  /// custom chrome keeps the default body: there is nothing to drag.
  Future<void> startDragging() async {}
}

abstract class TrayService {
  bool get isSupported;

  Future<void> initialize({
    required void Function() onOpenApp,
    required void Function() onTogglePomodoro,
    required void Function() onQuickCheckin,
    required void Function() onToggleMiniMode,
    required void Function() onLockNow,
    required void Function() onQuit,
  });

  Future<void> updateTooltip(String tooltip);
  Future<void> updateState({
    required bool timerRunning,
    required bool lockEnabled,
    required bool inMiniMode,
  });
  Future<void> notifyFallback({required String title, required String body});
  Future<void> dispose();
}

abstract class StartupService {
  bool get isSupported;

  Future<bool> isEnabled();
  Future<void> setEnabled(bool enabled);
}

abstract class MiniModeController {
  bool get isSupported;
  bool get isMiniMode;
  MiniModeStyle get style;

  /// The surface on screen, which decides the window size.
  MiniModeSurface get surface;

  /// Whether the mini window is pinned above other windows.
  bool get alwaysOnTop;

  Future<void> enterMiniMode();
  Future<void> exitMiniMode();
  Future<void> toggle();
  Future<void> setStyle(MiniModeStyle style);
  Future<void> setSurface(MiniModeSurface surface);
  Future<void> setAlwaysOnTop(bool alwaysOnTop);

  /// Starts an OS window drag from the mini surface (#164). The mini window has
  /// no title bar, so without this it cannot be moved at all.
  Future<void> beginDrag() async {}

  /// Clamps the mini window back inside the display it was dragged on and
  /// remembers where it was left (#164).
  Future<void> endDrag() async {}

  /// Called when the controller changes state outside a call the app made, so
  /// the shell can repaint.
  void onStateChanged(void Function() handler);

  /// Detaches the listener registered with [onStateChanged].
  void clearStateChanged() {}
}

class NoopWindowService extends WindowService {
  @override
  bool get isSupported => false;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> show() async {}
  @override
  Future<void> hide() async {}
  @override
  Future<void> focus() async {}
  @override
  Future<void> minimize() async {}
  @override
  Future<void> toggleMaximize() async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> setAlwaysOnTop(bool alwaysOnTop) async {}
  @override
  Future<void> setSize({required double width, required double height}) async {}
  @override
  Future<void> setMinimumSize({
    required double width,
    required double height,
  }) async {}
  @override
  Future<List<DisplayWorkArea>> workAreas() async => const [];
  @override
  Future<bool> isVisible() async => true;
  @override
  Future<bool> isMaximized() async => false;
  @override
  Future<WindowBounds?> getBounds() async => null;
  @override
  Future<void> restoreBounds(WindowBounds bounds) async {}
  @override
  void onCloseRequested(void Function() handler) {}
}

class NoopTrayService extends TrayService {
  @override
  bool get isSupported => false;
  @override
  Future<void> initialize({
    required void Function() onOpenApp,
    required void Function() onTogglePomodoro,
    required void Function() onQuickCheckin,
    required void Function() onToggleMiniMode,
    required void Function() onLockNow,
    required void Function() onQuit,
  }) async {}
  @override
  Future<void> updateTooltip(String tooltip) async {}
  @override
  Future<void> updateState({
    required bool timerRunning,
    required bool lockEnabled,
    required bool inMiniMode,
  }) async {}
  @override
  Future<void> notifyFallback({
    required String title,
    required String body,
  }) async {}
  @override
  Future<void> dispose() async {}
}

class NoopStartupService extends StartupService {
  @override
  bool get isSupported => false;
  @override
  Future<bool> isEnabled() async => false;
  @override
  Future<void> setEnabled(bool enabled) async {}
}

class NoopMiniModeController extends MiniModeController {
  MiniModeStyle _style = MiniModeStyle.card;
  MiniModeSurface _surface = MiniModeSurface.timer;
  bool _alwaysOnTop = false;

  @override
  bool get isSupported => false;
  @override
  bool get isMiniMode => false;
  @override
  MiniModeStyle get style => _style;
  @override
  MiniModeSurface get surface => _surface;
  @override
  bool get alwaysOnTop => _alwaysOnTop;
  @override
  Future<void> enterMiniMode() async {}
  @override
  Future<void> exitMiniMode() async {}
  @override
  Future<void> toggle() async {}
  @override
  Future<void> setStyle(MiniModeStyle style) async {
    _style = style;
  }
  @override
  Future<void> setSurface(MiniModeSurface surface) async {
    _surface = surface;
  }
  @override
  Future<void> setAlwaysOnTop(bool alwaysOnTop) async {
    _alwaysOnTop = alwaysOnTop;
  }
  @override
  void onStateChanged(void Function() handler) {}
}
