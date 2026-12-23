import 'package:flutter/services.dart';
import '../keep_awake_adapter.dart';

/// Android keep-awake implementation via the native `com.saaty.app/hard_mode`
/// MethodChannel (`setKeepScreenOn`).
class AndroidKeepAwakeAdapter extends KeepAwakeAdapter {
  static const MethodChannel _channel = MethodChannel('com.saaty.app/hard_mode');

  @override
  Future<void> setEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('setKeepScreenOn', enabled);
    } catch (_) {
      // Ignore on unsupported channels/tests.
    }
  }
}
