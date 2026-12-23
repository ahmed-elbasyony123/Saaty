import 'dart:async';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';
import '../platform/platform.dart';

/// Central haptic feedback service for the whole app.
///
/// Tuned for crisp, unmistakable tactile feedback on Android motors (including
/// devices without amplitude control), with reliable fallback to Flutter's
/// [HapticFeedback] when needed.
class HapticService {
  HapticService._();
  static final HapticService instance = HapticService._();

  static const prefsKey = 'saaty_haptics_enabled';

  bool _enabled = true;
  bool get enabled => _enabled;

  bool _capsLoaded = false;
  bool _hasVibrator = false;
  bool _hasAmplitudeControl = false;

  static bool get _supported => AppDependencies.current.capabilities.supportsHaptics;

  /// Reads the saved switch value and detects device vibrator capabilities.
  Future<void> load() async {
    if (!_supported) {
      _enabled = false;
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(prefsKey) ?? true;
    } catch (_) {
      _enabled = true;
    }
    await _probeCapabilities();
  }

  Future<void> _probeCapabilities() async {
    if (_capsLoaded || !_supported) return;
    try {
      final has = await Vibration.hasVibrator() == true;
      _hasVibrator = has;
      if (has) {
        _hasAmplitudeControl = await Vibration.hasAmplitudeControl() == true;
      }
      _capsLoaded = true;
    } catch (_) {
      // Do not permanently lock _capsLoaded = true on a transient early error.
      _hasVibrator = false;
      _hasAmplitudeControl = false;
    }
  }

  /// Saves the switch value. Does not vibrate.
  Future<void> setEnabled(bool value) async {
    if (!_supported) {
      _enabled = false;
      return;
    }
    _enabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, value);
    } catch (_) {
      // Keep the in-memory value even if storage fails.
    }
  }

  static Future<void> _vibrate(
    int ms, {
    int amplitude = 255,
    Future<void> Function()? fallback,
  }) async {
    if (!_supported || !instance._enabled) return;
    // Always fire the platform semantic feedback synchronously for zero-latency feel,
    // then drive the hardware motor with Vibration for full Android strength.
    await instance._probeCapabilities();
    try {
      if (instance._hasVibrator) {
        if (instance._hasAmplitudeControl && amplitude > 0) {
          await Vibration.vibrate(duration: ms, amplitude: amplitude);
        } else {
          await Vibration.vibrate(duration: ms);
        }
        return;
      }
    } catch (_) {
      // Fall through to Flutter's built-in HapticFeedback below.
    }
    try {
      await (fallback?.call() ?? HapticFeedback.mediumImpact());
    } catch (_) {
      // Ignore on platforms without haptic support.
    }
  }

  static Future<void> _vibratePattern(
    List<int> pattern, {
    List<int>? intensities,
    Future<void> Function()? fallback,
  }) async {
    if (!_supported || !instance._enabled) return;
    await instance._probeCapabilities();
    try {
      if (instance._hasVibrator) {
        if (instance._hasAmplitudeControl &&
            intensities != null &&
            intensities.length == pattern.length) {
          await Vibration.vibrate(pattern: pattern, intensities: intensities);
        } else {
          await Vibration.vibrate(pattern: pattern);
        }
        return;
      }
    } catch (_) {
      // Fall through to Flutter's built-in HapticFeedback below.
    }
    try {
      await (fallback?.call() ?? HapticFeedback.heavyImpact());
    } catch (_) {
      // Ignore on platforms without haptic support.
    }
  }

  /// Crisp button tap. Use for normal buttons, chips, and keypad presses.
  static void tap() {
    if (!instance._enabled) return;
    unawaited(
      _vibrate(
        42,
        amplitude: 230,
        fallback: HapticFeedback.mediumImpact,
      ),
    );
  }

  /// Distinct tick. Use for tabs, choice chips, sliders, and switches.
  static void select() {
    if (!instance._enabled) return;
    unawaited(
      _vibrate(
        32,
        amplitude: 195,
        fallback: HapticFeedback.lightImpact,
      ),
    );
  }

  /// Strong pulse. Use for PIN digits, Pomodoro start/pause, and saving entries.
  static void medium() {
    if (!instance._enabled) return;
    unawaited(
      _vibrate(
        68,
        amplitude: 255,
        fallback: HapticFeedback.heavyImpact,
      ),
    );
  }

  /// Energetic celebratory pattern for completed Pomodoro sessions, goals,
  /// unlocked chests, and streak milestones.
  static Future<void> success() async {
    if (!instance._enabled) return;
    await _vibratePattern(
      const [0, 70, 55, 105, 55, 145],
      intensities: const [0, 225, 0, 255, 0, 255],
      fallback: HapticFeedback.heavyImpact,
    );
  }

  /// Strong double buzz for wrong PIN, cancelled Pomodoro, or validation errors.
  static Future<void> error() async {
    if (!instance._enabled) return;
    await _vibratePattern(
      const [0, 100, 60, 110],
      intensities: const [0, 255, 0, 255],
      fallback: HapticFeedback.vibrate,
    );
  }
}
