import '../desktop_shell.dart';

// The window is real as of #29; the tray and startup adapters follow.
export 'desktop_window_service.dart';

/// Desktop shell stub implementations (wired to `tray_manager`,
/// `launch_at_startup`, and Mini Mode in #29 and #33).
class DesktopTrayService extends NoopTrayService {}

class DesktopStartupService extends NoopStartupService {}

class DesktopMiniModeController extends NoopMiniModeController {}
