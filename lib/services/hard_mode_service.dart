import 'package:flutter/services.dart';
import '../platform/android/android_keep_awake_adapter.dart';
import '../platform/platform.dart';

/// Bridges Flutter to Android's native Screen Pinning (`startLockTask` /
/// `stopLockTask`), OLED keep-screen-on, Pomodoro Foreground Service,
/// Floating Overlay Quick Check-in over other apps, and Battery level.
class HardModeService {
  static const MethodChannel _channel =
      MethodChannel(AndroidKeepAwakeAdapter.channelName);

  static PlatformCapabilities get _caps => AppDependencies.current.capabilities;

  static Future<bool> startScreenPinning() async {
    if (!_caps.supportsScreenPinning) return false;
    try {
      final res = await _channel.invokeMethod<bool>('startLockTask');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> stopScreenPinning() async {
    if (!_caps.supportsScreenPinning) return;
    try {
      await _channel.invokeMethod<void>('stopLockTask');
    } catch (_) {
      // Ignore if not pinned or platform unsupported.
    }
  }

  /// Returns false when the Android display is turned off (sleep/lock), so
  /// Hard Mode does not penalize the user for turning off their screen.
  static Future<bool> isScreenInteractive() async {
    if (!_caps.supportsHardMode) return true;
    try {
      final res = await _channel.invokeMethod<bool>('isScreenOn');
      return res ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Returns the current Android battery percentage (0..100), or null if unavailable.
  static Future<int?> getBatteryLevel() async {
    if (!_caps.supportsBatteryLevel) return null;
    try {
      final res = await _channel.invokeMethod<int>('getBatteryLevel');
      if (res != null && res >= 0 && res <= 100) return res;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Whether the device is plugged in and charging right now.
  static Future<bool> isCharging() async {
    if (!_caps.supportsBatteryLevel) return false;
    try {
      final res = await _channel.invokeMethod<bool>('isCharging');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Keeps the screen awake via the OS-neutral [KeepAwakeAdapter].
  static Future<void> setKeepScreenOn(bool enabled) async {
    await AppDependencies.current.keepAwake.setEnabled(enabled);
  }

  /// Starts the optional Android foreground service to keep the Pomodoro timer
  /// and live countdown notification alive under aggressive battery optimization.
  static Future<bool> startForegroundTimer({
    required int endTimeEpochMs,
    required String title,
    required String body,
    int totalSec = 0,
    bool overtime = false,
  }) async {
    if (!_caps.supportsForegroundTimerService) return false;
    try {
      final res = await _channel.invokeMethod<bool>('startForegroundTimer', {
        'endTimeMs': endTimeEpochMs,
        'totalSec': totalSec,
        'title': title,
        'body': body,
        // With overtime on the service must keep the notification alive past
        // the end and count up from it, rather than stopping at 00:00 (#112).
        'overtime': overtime,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  /// Stops the Android Pomodoro foreground service if running.
  static Future<void> stopForegroundTimer() async {
    if (!_caps.supportsForegroundTimerService) return;
    try {
      await _channel.invokeMethod<void>('stopForegroundTimer');
    } catch (_) {
      // Ignore on unsupported platforms.
    }
  }

  /// Returns true if the app has Android's SYSTEM_ALERT_WINDOW permission.
  static Future<bool> canDrawOverlays() async {
    if (!_caps.supportsOverlayPermission) return false;
    try {
      final res = await _channel.invokeMethod<bool>('canDrawOverlays');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  /// Opens Android's "Display over other apps" settings screen for Saaty.
  static Future<bool> requestOverlayPermission() async {
    if (!_caps.supportsOverlayPermission) return false;
    try {
      final res = await _channel.invokeMethod<bool>('requestOverlayPermission');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  /// Displays the floating check-in pop-up immediately over other apps.
  static Future<bool> showOverlayCheckin({
    required int hour,
    String? prompt,
  }) async {
    if (!_caps.supportsOverlayPermission) return false;
    try {
      final res = await _channel.invokeMethod<bool>('showOverlayCheckin', {
        'hour': hour,
        if (prompt != null) 'prompt': prompt,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  /// Schedules native Android overlay check-in pop-ups at the user's check-in hours.
  static Future<bool> scheduleOverlayCheckins({
    required int startHour,
    required int endHour,
    required int intervalHours,
  }) async {
    if (!_caps.supportsOverlayPermission) return false;
    try {
      final res = await _channel.invokeMethod<bool>('scheduleOverlayCheckins', {
        'startHour': startHour,
        'endHour': endHour,
        'intervalHours': intervalHours,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  /// Cancels any scheduled native overlay check-in pop-ups.
  static Future<void> cancelOverlayCheckins() async {
    if (!_caps.supportsOverlayPermission) return;
    try {
      await _channel.invokeMethod<void>('cancelOverlayCheckins');
    } catch (_) {
      // Ignore on unsupported platforms.
    }
  }
}
