/// Seam 1: Cross-platform keep-awake control.
///
/// Activated during active focus / Cinema mode (and OLED AOD on Android) and
/// always released on pause, stop, dispose, or exit.
abstract class KeepAwakeAdapter {
  Future<void> setEnabled(bool enabled);

  Future<void> enable() => setEnabled(true);
  Future<void> disable() => setEnabled(false);
}

/// Safe no-op implementation used on unsupported targets and in tests.
class NoopKeepAwakeAdapter extends KeepAwakeAdapter {
  @override
  Future<void> setEnabled(bool enabled) async {}
}

/// Tracks a single keep-awake lease to avoid redundant platform calls and ensure
/// balanced acquire/release transitions.
class KeepAwakeLease {
  KeepAwakeLease(this._adapter);

  final KeepAwakeAdapter _adapter;
  bool _held = false;

  bool get isHeld => _held;

  Future<void> sync({required bool shouldKeepAwake}) async {
    if (_held == shouldKeepAwake) return;
    _held = shouldKeepAwake;
    await _adapter.setEnabled(shouldKeepAwake);
  }

  Future<void> release() => sync(shouldKeepAwake: false);
}
