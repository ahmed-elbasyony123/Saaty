import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';

class SettingsService {
  static const _settingsKey = 'saaty_settings_v2';
  static const _statsKey = 'saaty_stats_v2';

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null) return AppSettings();
    return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, settings.encode());
  }

  Future<Map<String, int>> loadTodayStats() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_statsKey);
    final today = formatDateKey(DateTime.now());
    if (raw != null) {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      if (map['date'] == today) {
        return {
          'focusMinutes': (map['focusMinutes'] as num?)?.toInt() ?? 0,
          'pomodoros': (map['pomodoros'] as num?)?.toInt() ?? 0,
        };
      }
    }
    return {'focusMinutes': 0, 'pomodoros': 0};
  }

  Future<void> saveTodayStats(int focusMinutes, int pomodoros) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _statsKey,
      jsonEncode({
        'date': formatDateKey(DateTime.now()),
        'focusMinutes': focusMinutes,
        'pomodoros': pomodoros,
      }),
    );
  }
}
