import '../desktop_shell.dart';

/// Desktop shell stub implementations (wired to `window_manager`, `tray_manager`,
/// `launch_at_startup`, and Mini Mode in #29 and #33).
class DesktopWindowService extends WindowService {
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
}

class DesktopTrayService extends TrayService {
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
  Future<void> notifyFallback({required String title, required String body}) async {}
  @override
  Future<void> dispose() async {}
}

class DesktopStartupService extends StartupService {
  @override
  bool get isSupported => false;
  @override
  Future<bool> isEnabled() async => false;
  @override
  Future<void> setEnabled(bool enabled) async {}
}

class DesktopMiniModeController extends MiniModeController {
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
