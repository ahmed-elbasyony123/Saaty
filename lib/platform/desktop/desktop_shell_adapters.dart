import '../desktop_shell.dart';

/// Desktop shell stub implementations (wired to `window_manager`, `tray_manager`,
/// `launch_at_startup`, and Mini Mode in #29 and #33).
class DesktopWindowService extends NoopWindowService {}

class DesktopTrayService extends NoopTrayService {}

class DesktopStartupService extends NoopStartupService {}

class DesktopMiniModeController extends NoopMiniModeController {}
