import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../services/app_log.dart';
import '../desktop_shell.dart';

/// Where the window geometry is remembered between launches.
///
/// Kept apart from the synced settings on purpose: a window position belongs to
/// one machine and one monitor layout, so it must never travel to another
/// device.
abstract class WindowBoundsStore {
  Future<WindowBounds?> load();
  Future<void> save(WindowBounds bounds);
}

class SharedPreferencesWindowBoundsStore implements WindowBoundsStore {
  const SharedPreferencesWindowBoundsStore();

  static const String storageKey = 'saaty_window_bounds_v1';

  @override
  Future<WindowBounds?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      final x = (map['x'] as num?)?.toDouble();
      final y = (map['y'] as num?)?.toDouble();
      final width = (map['width'] as num?)?.toDouble();
      final height = (map['height'] as num?)?.toDouble();
      if (x == null || y == null || width == null || height == null) {
        return null;
      }
      return WindowBounds(x: x, y: y, width: width, height: height);
    } catch (e, st) {
      logError('loadWindowBounds', e, st);
      return null;
    }
  }

  @override
  Future<void> save(WindowBounds bounds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        storageKey,
        jsonEncode({
          'x': bounds.x,
          'y': bounds.y,
          'width': bounds.width,
          'height': bounds.height,
        }),
      );
    } catch (e, st) {
      logError('saveWindowBounds', e, st);
    }
  }
}

/// Pure-Dart [WindowBoundsStore] for tests.
class InMemoryWindowBoundsStore implements WindowBoundsStore {
  InMemoryWindowBoundsStore([this._bounds]);

  WindowBounds? _bounds;

  WindowBounds? get saved => _bounds;

  @override
  Future<WindowBounds?> load() async => _bounds;

  @override
  Future<void> save(WindowBounds bounds) async {
    _bounds = bounds;
  }
}
