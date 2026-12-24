import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import '../platform/settings_store.dart';
import 'app_log.dart';
import 'security_service.dart';
import 'sync_stamp_service.dart';

class SettingsService implements SettingsStore {
  static const _settingsKey = 'saaty_settings_v2';
  static const _statsKey = 'saaty_stats_v2';

  Future<AppSettings> loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_settingsKey);
      if (raw == null) {
        final fresh = AppSettings(syncUserId: newSyncId());
        await prefs.setString(_settingsKey, fresh.encode());
        return fresh;
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;

      // Migration from older versions that stored the PIN as plain text.
      final legacyPin = map.remove('appPin');
      final hasPinHash = ((map['pinHash'] as String?) ?? '').isNotEmpty;
      if (!hasPinHash &&
          legacyPin is String &&
          SecurityService.isValidPin(legacyPin)) {
        map['pinHash'] = SecurityService.hashPin(legacyPin);
        await prefs.setString(_settingsKey, jsonEncode(map));
      }

      var loaded = AppSettings.fromJson(map);
      // Every install needs its own sync id, otherwise all users share one
      // cloud row and one leaderboard row.
      if (loaded.syncUserId.trim().isEmpty ||
          loaded.syncUserId.trim() == 'default_user') {
        loaded = loaded.copyWith(syncUserId: newSyncId());
        await prefs.setString(_settingsKey, loaded.encode());
      }
      // Fill the built-in Supabase project when the saved settings are empty.
      if (loaded.supabaseUrl.trim().isEmpty ||
          loaded.supabaseAnonKey.trim().isEmpty) {
        loaded = loaded.copyWith(
          supabaseUrl: loaded.supabaseUrl.trim().isEmpty
              ? kDefaultSupabaseUrl
              : loaded.supabaseUrl,
          supabaseAnonKey: loaded.supabaseAnonKey.trim().isEmpty
              ? kDefaultSupabaseAnonKey
              : loaded.supabaseAnonKey,
        );
        await prefs.setString(_settingsKey, loaded.encode());
      }
      return loaded;
    } catch (e, st) {
      logError('loadSettings', e, st);
      return AppSettings();
    }
  }

  /// One-time migration: older versions counted pomodoros only for today
  /// (`todayPomodoros`) and did not store a lifetime total. Copy today's
  /// saved count into [totalPomodoros] once, then mark migration done.
  static ({int total, bool migrated}) migrateTotalPomodoros({
    required int totalPomodoros,
    required int todayPomodoros,
    required bool alreadyMigrated,
  }) {
    if (alreadyMigrated) {
      return (total: totalPomodoros, migrated: true);
    }
    if (totalPomodoros > 0) {
      return (total: totalPomodoros, migrated: true);
    }
    return (
      total: todayPomodoros < 0 ? 0 : todayPomodoros,
      migrated: true,
    );
  }

  static String newSyncId() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(12, (_) => rnd.nextInt(256));
    return 'u_${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
  }

  /// Removes Saaty's own SharedPreferences keys (leaves the Clerk session
  /// storage untouched so the user stays signed in).
  Future<void> resetLocalPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in const [
        _settingsKey,
        _statsKey,
        'saaty_categories_v1',
        'saaty_tags_v1',
        'saaty_quiet_windows_v1',
        'saaty_haptics_enabled',
        'saaty_active_pomo_v1',
        'saaty_last_streak_repair_month_v1',
        'saaty_last_update_check_ms_v1',
        'saaty_dismissed_update_ver_v1',
        SharedPreferencesSyncStampStore.storageKey,
      ]) {
        await prefs.remove(key);
      }
    } catch (e, st) {
      logError('resetLocalPrefs', e, st);
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_settingsKey, settings.encode());
    } catch (e, st) {
      logError('saveSettings', e, st);
    }
  }

  Future<Map<String, int>> loadTodayStats() async {
    try {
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
    } catch (e, st) {
      logError('loadTodayStats', e, st);
    }
    return {'focusMinutes': 0, 'pomodoros': 0};
  }

  Future<void> saveTodayStats(int focusMinutes, int pomodoros) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _statsKey,
        jsonEncode({
          'date': formatDateKey(DateTime.now()),
          'focusMinutes': focusMinutes,
          'pomodoros': pomodoros,
        }),
      );
    } catch (e, st) {
      logError('saveTodayStats', e, st);
    }
  }
}
