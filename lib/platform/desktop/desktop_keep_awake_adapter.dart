import 'package:wakelock_plus/wakelock_plus.dart';
import '../keep_awake_adapter.dart';

/// Desktop keep-awake adapter backed by `wakelock_plus`.
///
/// Uses Win32 `SetThreadExecutionState` on Windows; always called through
/// [KeepAwakeLease] so sleep prevention is cleared on pause, stop, dispose, or exit.
class DesktopKeepAwakeAdapter extends KeepAwakeAdapter {
  @override
  Future<void> setEnabled(bool enabled) async {
    try {
      if (enabled) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {
      // Ignore in headless/test environments or unsupported desktops.
    }
  }
}
