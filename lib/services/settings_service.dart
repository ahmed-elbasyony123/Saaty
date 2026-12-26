import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import '../platform/flutter_secure_secret_store.dart';
import '../platform/secure_secret_store.dart';
import '../platform/settings_store.dart';
import 'app_log.dart';
import 'e2ee_passphrase_service.dart';
import 'security_service.dart';
import 'sync_stamp_service.dart';

class SettingsService implements SettingsStore {
  SettingsService({SecureSecretStore? secrets})
      : _secrets = secrets ?? FlutterSecureSecretStore(),
        _passphrases =
            E2eePassphraseService(secrets ?? FlutterSecureSecretStore());

  final SecureSecretStore _secrets;
  final E2eePassphraseService _passphrases;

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
      // The passphrase and Notion integration credentials live in the OS
      // secret store, never in this JSON. Older builds wrote them here, so the
      // first load after upgrade migrates them out and rewrites without them.
      final fromPrefs = (map['e2eePassphrase'] as String?)?.trim() ?? '';
      final stored = await _passphrases.load();
      var dirty = false;
      if (fromPrefs.isNotEmpty || stored.isNotEmpty) {
        final passphrase = stored.isNotEmpty ? stored : fromPrefs;
        if (stored.isEmpty) await _passphrases.saveVerified(fromPrefs);
        if (fromPrefs.isNotEmpty) dirty = true;
        loaded = loaded.copyWith(e2eePassphrase: passphrase);
      }
      final notionTokenFromPrefs =
          (map['notionToken'] as String?)?.trim() ?? '';
      var storedNotionToken = '';
      try {
        storedNotionToken =
            (await _secrets.read(SecretKeys.notionToken) ?? '').trim();
      } catch (_) {}
      if (notionTokenFromPrefs.isNotEmpty || storedNotionToken.isNotEmpty) {
        final token = storedNotionToken.isNotEmpty
            ? storedNotionToken
            : notionTokenFromPrefs;
        if (storedNotionToken.isEmpty) {
          try {
            await _secrets.write(SecretKeys.notionToken, token);
          } catch (_) {}
        }
        if (notionTokenFromPrefs.isNotEmpty) dirty = true;
        loaded = loaded.copyWith(notionToken: token);
      }
      final notionDbFromPrefs =
          (map['notionDatabaseId'] as String?)?.trim() ?? '';
      var storedNotionDb = '';
      try {
        storedNotionDb =
            (await _secrets.read(SecretKeys.notionDatabaseId) ?? '').trim();
      } catch (_) {}
      if (notionDbFromPrefs.isNotEmpty || storedNotionDb.isNotEmpty) {
        final dbId =
            storedNotionDb.isNotEmpty ? storedNotionDb : notionDbFromPrefs;
        if (storedNotionDb.isEmpty) {
          try {
            await _secrets.write(SecretKeys.notionDatabaseId, dbId);
          } catch (_) {}
        }
        if (notionDbFromPrefs.isNotEmpty) dirty = true;
        loaded = loaded.copyWith(notionDatabaseId: dbId);
      }
      final notionTasksDbFromPrefs =
          (map['notionTasksDatabaseId'] as String?)?.trim() ?? '';
      var storedNotionTasksDb = '';
      try {
        storedNotionTasksDb =
            (await _secrets.read(SecretKeys.notionTasksDatabaseId) ?? '')
                .trim();
      } catch (_) {}
      if (notionTasksDbFromPrefs.isNotEmpty ||
          storedNotionTasksDb.isNotEmpty) {
        final tasksDbId = storedNotionTasksDb.isNotEmpty
            ? storedNotionTasksDb
            : notionTasksDbFromPrefs;
        if (storedNotionTasksDb.isEmpty) {
          try {
            await _secrets.write(SecretKeys.notionTasksDatabaseId, tasksDbId);
          } catch (_) {}
        }
        if (notionTasksDbFromPrefs.isNotEmpty) dirty = true;
        loaded = loaded.copyWith(notionTasksDatabaseId: tasksDbId);
      }
      if (dirty) {
        final cleaned = Map<String, dynamic>.from(map)
          ..remove('e2eePassphrase')
          ..remove('notionToken')
          ..remove('notionDatabaseId')
          ..remove('notionTasksDatabaseId');
        await prefs.setString(_settingsKey, jsonEncode(cleaned));
      }
      // Every install needs its own sync id, otherwise all users share one
      // cloud row and one leaderboard row.
      if (loaded.syncUserId.trim().isEmpty ||
          loaded.syncUserId.trim() == 'default_user') {
        loaded = loaded.copyWith(syncUserId: newSyncId());
        await prefs.setString(_settingsKey, encodeForPrefs(loaded));
      }
      // Fill the built-in Supabase project when the saved settings are empty
      // or still hold the typoed URL shipped in v1.7.0.
      final needsDefaultUrl = _needsDefaultSupabaseUrl(loaded.supabaseUrl);
      if (needsDefaultUrl || loaded.supabaseAnonKey.trim().isEmpty) {
        loaded = loaded.copyWith(
          supabaseUrl:
              needsDefaultUrl ? kDefaultSupabaseUrl : loaded.supabaseUrl,
          supabaseAnonKey: loaded.supabaseAnonKey.trim().isEmpty
              ? kDefaultSupabaseAnonKey
              : loaded.supabaseAnonKey,
        );
        await prefs.setString(_settingsKey, encodeForPrefs(loaded));
      }
      return loaded;
    } catch (e, st) {
      logError('loadSettings', e, st);
      return AppSettings();
    }
  }

  static bool _needsDefaultSupabaseUrl(String raw) {
    final normalized = raw.trim().replaceAll(RegExp(r'/+$'), '').toLowerCase();
    return normalized.isEmpty || normalized == kLegacyTypoSupabaseUrl;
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
        'saaty_sounds_enabled',
        'saaty_active_pomo_v1',
        'saaty_last_streak_repair_month_v1',
        'saaty_last_update_check_ms_v1',
        'saaty_dismissed_update_ver_v1',
        'saaty_claimed_achievements_v1',
        'saaty_claimed_chests_v1',
        'saaty_friend_quest_week_v1',
        'saaty_daily_quests_claimed_v1',
        'saaty_pomo_flip_clock_mode',
        'saaty_pomo_flip_clock_theme',
        'saaty_pomo_show_clock_battery',
        'saaty_last_fired_slot_keys_v1',
        'saaty_last_fired_goal_deadline_keys_v1',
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
      final token = settings.notionToken.trim();
      try {
        if (token.isEmpty) {
          await _secrets.delete(SecretKeys.notionToken);
        } else {
          await _secrets.write(SecretKeys.notionToken, token);
        }
      } catch (_) {}
      final dbId = settings.notionDatabaseId.trim();
      try {
        if (dbId.isEmpty) {
          await _secrets.delete(SecretKeys.notionDatabaseId);
        } else {
          await _secrets.write(SecretKeys.notionDatabaseId, dbId);
        }
      } catch (_) {}
      final tasksDbId = settings.notionTasksDatabaseId.trim();
      try {
        if (tasksDbId.isEmpty) {
          await _secrets.delete(SecretKeys.notionTasksDatabaseId);
        } else {
          await _secrets.write(SecretKeys.notionTasksDatabaseId, tasksDbId);
        }
      } catch (_) {}
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_settingsKey, encodeForPrefs(settings));
    } catch (e, st) {
      logError('saveSettings', e, st);
    }
  }

  /// The settings JSON as it is written to SharedPreferences: everything
  /// except the secrets owned by the OS secret store.
  ///
  /// Stripping them here is the second half of the guard that makes a silent
  /// passphrase change or plaintext token leak impossible.
  static String encodeForPrefs(AppSettings settings) => jsonEncode(
        Map<String, dynamic>.from(settings.toJson())
          ..remove('e2eePassphrase')
          ..remove('notionToken')
          ..remove('notionDatabaseId')
          ..remove('notionTasksDatabaseId'),
      );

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
