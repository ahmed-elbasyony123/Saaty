import 'dart:async';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';

/// Central haptic feedback service for the whole app.
///
/// [enabled] is stored in SharedPreferences and also mirrored in
/// [AppSettings.hapticsEnabled]. When the user turns haptics off, every
/// method below does nothing.
///
/// Probes device vibrator capabilities once (`hasVibrator` and
/// `hasAmplitudeControl`) so Android devices without amplitude control never
/// drop vibrations silently, and falls back to Flutter's [HapticFeedback].
class HapticService {
  HapticService._();
  static final HapticService instance = HapticService._();

  static const prefsKey = 'saaty_haptics_enabled';

  bool _enabled = true;
  bool get enabled => _enabled;

  bool _capsLoaded = false;
  bool _hasVibrator = false;
  bool _hasAmplitudeControl = false;

  /// Reads the saved switch value and detects device vibrator capabilities.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(prefsKey) ?? true;
    } catch (_) {
      _enabled = true;
    }
    await _probeCapabilities();
  }

  Future<void> _probeCapabilities() async {
    if (_capsLoaded) return;
    _capsLoaded = true;
    try {
      _hasVibrator = await Vibration.hasVibrator() == true;
      if (_hasVibrator) {
        _hasAmplitudeControl = await Vibration.hasAmplitudeControl() == true;
      }
    } catch (_) {
      _hasVibrator = false;
      _hasAmplitudeControl = false;
    }
  }

  /// Saves the switch value. Does not vibrate.
  Future<void> setEnabled(bool value) async {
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
    int amplitude = -1,
    Future<void> Function()? fallback,
  }) async {
    if (!instance._enabled) return;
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
      await (fallback?.call() ?? HapticFeedback.lightImpact());
    } catch (_) {
      // Ignore on platforms without haptic support.
    }
  }

  static Future<void> _vibratePattern(
    List<int> pattern, {
    List<int>? intensities,
    Future<void> Function()? fallback,
  }) async {
    if (!instance._enabled) return;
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

  /// Light click. Use for normal buttons, chips, and PIN digits.
  static void tap() {
    if (!instance._enabled) return;
    unawaited(
      _vibrate(
        20,
        amplitude: 128,
        fallback: HapticFeedback.lightImpact,
      ),
    );
  }

  /// Short tick. Use for tabs, choice chips, and switches.
  static void select() {
    if (!instance._enabled) return;
    unawaited(
      _vibrate(
        15,
        amplitude: 96,
        fallback: HapticFeedback.selectionClick,
      ),
    );
  }

  /// Clear pulse. Use for start/stop, focus actions, and saving an entry.
  static void medium() {
    if (!instance._enabled) return;
    unawaited(
      _vibrate(
        38,
        amplitude: 192,
        fallback: HapticFeedback.mediumImpact,
      ),
    );
  }

  /// Double celebratory pulse: medium, then heavy.
  /// Use for finished sessions, goals, XP chests, and streak celebrations.
  static Future<void> success() async {
    if (!instance._enabled) return;
    await _vibratePattern(
      const [0, 45, 75, 90],
      intensities: const [0, 190, 0, 255],
      fallback: HapticFeedback.heavyImpact,
    );
  }

  /// Two fast heavy pulses. Use for a wrong PIN or failed check.
  static Future<void> error() async {
    if (!instance._enabled) return;
    await _vibratePattern(
      const [0, 70, 60, 70],
      intensities: const [0, 255, 0, 255],
      fallback: HapticFeedback.vibrate,
    );
  }
}
