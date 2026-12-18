import 'package:flutter/services.dart';

/// Bridges Flutter to Android's native Screen Pinning (`startLockTask` /
/// `stopLockTask`), OLED keep-screen-on, and optional Pomodoro Foreground
/// Service. Fails silently on platforms where these APIs are unavailable.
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

  /// Starts the optional Android foreground service to keep the Pomodoro timer
  /// and live countdown notification alive under aggressive battery optimization.
  static Future<bool> startForegroundTimer({
    required int endTimeEpochMs,
    required String title,
    required String body,
  }) async {
    try {
      final res = await _channel.invokeMethod<bool>('startForegroundTimer', {
        'endTimeMs': endTimeEpochMs,
        'title': title,
        'body': body,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  /// Stops the Android Pomodoro foreground service if running.
  static Future<void> stopForegroundTimer() async {
    try {
      await _channel.invokeMethod<void>('stopForegroundTimer');
    } catch (_) {
      // Ignore on unsupported platforms.
    }
  }
}
