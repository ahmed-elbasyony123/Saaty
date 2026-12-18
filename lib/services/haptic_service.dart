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
/// Vibrates through the device vibrator first, because some Android phones
/// ignore Flutter's built-in haptic feedback when the system "touch feedback"
/// setting is off. Falls back to HapticFeedback when vibration fails.
class HapticService {
  HapticService._();
  static final HapticService instance = HapticService._();

  static const prefsKey = 'saaty_haptics_enabled';

  bool _enabled = true;
  bool get enabled => _enabled;

  /// Reads the saved switch value. Default is on.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(prefsKey) ?? true;
    } catch (_) {
      _enabled = true;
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

  static Future<void> _vibrate(int ms, {int amplitude = -1}) async {
    if (!instance._enabled) return;
    try {
      await Vibration.vibrate(duration: ms, amplitude: amplitude);
    } catch (_) {
      await HapticFeedback.lightImpact();
    }
  }

  /// Light click. Use for normal buttons, chips, and PIN digits.
  static void tap() {
    if (!instance._enabled) return;
    unawaited(_vibrate(14, amplitude: 90));
  }

  /// Short tick. Use for tabs, choice chips, and switches.
  static void select() {
    if (!instance._enabled) return;
    unawaited(_vibrate(10, amplitude: 60));
  }

  /// Clear pulse. Use for start/stop, cinema mode, and saving an entry.
  static void medium() {
    if (!instance._enabled) return;
    unawaited(_vibrate(28, amplitude: 160));
  }

  /// Double celebratory pulse: medium, then heavy after 90 ms.
  /// Use for finished sessions, goals, XP chests, and streak celebrations.
  static Future<void> success() async {
    if (!instance._enabled) return;
    unawaited(_vibrate(32, amplitude: 180));
    await Future.delayed(const Duration(milliseconds: 90));
    if (!instance._enabled) return;
    unawaited(_vibrate(58, amplitude: 255));
  }

  /// Two fast heavy pulses 70 ms apart. Use for a wrong PIN or failed check.
  static Future<void> error() async {
    if (!instance._enabled) return;
    unawaited(_vibrate(55, amplitude: 255));
    await Future.delayed(const Duration(milliseconds: 70));
    if (!instance._enabled) return;
    unawaited(_vibrate(55, amplitude: 255));
  }
}
