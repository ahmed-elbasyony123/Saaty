/// Seam 3: Split desktop shell units (no monolithic DesktopShell God Object).
///
/// Android and web receive thin no-op adapters; Windows implements native
/// `window_manager`, `tray_manager`, `launch_at_startup`, and Mini Mode in #29/#33.

enum MiniModeStyle { card, pill, dock }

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
  Future<void> close();
  Future<void> setAlwaysOnTop(bool alwaysOnTop);
  Future<void> setSize({required double width, required double height});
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

  Future<void> enterMiniMode();
  Future<void> exitMiniMode();
  Future<void> toggle();
  Future<void> setStyle(MiniModeStyle style);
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

  @override
  bool get isSupported => false;
  @override
  bool get isMiniMode => false;
  @override
  MiniModeStyle get style => _style;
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
}
