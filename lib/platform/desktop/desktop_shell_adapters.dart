import '../desktop_shell.dart';

// The window and the tray are real as of #29; startup follows, and Mini Mode
// lands with #33.
export 'desktop_startup_service.dart';
export 'desktop_tray_service.dart';
export 'desktop_window_service.dart';

class DesktopMiniModeController extends NoopMiniModeController {}
