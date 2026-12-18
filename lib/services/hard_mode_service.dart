import 'package:flutter/services.dart';

/// Bridges Flutter to Android's native Screen Pinning (`startLockTask` /
/// `stopLockTask`) for Pomodoro Hard Mode. Fails silently on platforms where
/// lock-task mode is unavailable so the Flutter-level protections still work.
class HardModeService {
  static const MethodChannel _channel = MethodChannel('com.saaty.app/hard_mode');

  static Future<bool> startScreenPinning() async {
    try {
      final res = await _channel.invokeMethod<bool>('startLockTask');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> stopScreenPinning() async {
    try {
      await _channel.invokeMethod<void>('stopLockTask');
    } catch (_) {
      // Ignore if not pinned or platform unsupported.
    }
  }

  /// Returns false when the Android display is turned off (sleep/lock), so
  /// Hard Mode does not penalize the user for turning off their screen.
  static Future<bool> isScreenInteractive() async {
    try {
      final res = await _channel.invokeMethod<bool>('isScreenOn');
      return res ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Keeps the screen awake (used by the OLED Always-On Focus Mode).
  static Future<void> setKeepScreenOn(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('setKeepScreenOn', enabled);
    } catch (_) {
      // Ignore on unsupported platforms.
    }
  }
}
