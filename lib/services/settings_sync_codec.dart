import 'dart:math' as math;
import '../models/app_models.dart';

/// Disjoint sync classification buckets for every field in [AppSettings].
enum SettingsSyncBucket {
  /// User profile and productivity preferences synced with last-write-wins.
  syncedPrefs,

  /// Gamification wallet fields synced with merge-safe rules.
  wallet,

  /// Device-, OS-, or UI-specific settings that never leave the device.
  deviceLocal,

  /// Passphrases, hashes, and integration credentials that never enter sync.
  secret,
}

/// Pure-Dart partition and merge codec keeping [AppSettings] unified for UI
/// while guaranteeing secrets and device-local settings never enter cloud sync.
class SettingsSyncCodec {
  const SettingsSyncCodec._();

  static const Set<String> syncedPrefsFields = {
    'displayName',
    'avatarEmoji',
    'themeColorKey',
    'mascotAccessory',
    'focusMinutes',
    'shortBreakMinutes',
    'longBreakMinutes',
    'pomodoroRounds',
    // A timer that behaves differently per device would be a bug: the
    // Pomodoro lengths are already synced beside it.
    'overtimeEnabled',
    'startHour',
    'endHour',
    'checkinIntervalHours',
    'recapEnabled',
    'recapHour',
    'goalDeadlineReminderEnabled',
    'goalDeadlineHour',
    'goalDeadlineLeadDays',
    'goalReviewIntervals',
    'smartDndEnabled',
    'friendQuestCode',
    'friendQuestPartner',
    'friendQuestTargetHours',
    'journalEnabled',
    'habitsEnabled',
    'insightsEnabled',
    'streaksEnabled',
    'goalsEnabled',
    'eisenhowerEnabled',
  };

  static const Set<String> walletFields = {
    'ownedShopItems',
    'bonusXp',
    'spentXp',
    'totalPomodoros',
    'streakFreezes',
  };

  static const Set<String> deviceLocalFields = {
    'reminderMode',
    'notificationSoundKey',
    'overlayCheckinEnabled',
    'hourlyEnabled',
    'autoPushToCalendar',
    'darkMode',
    'hapticsEnabled',
    'soundsEnabled',
    'flipToFocusEnabled',
    'doubleTapToAmoled',
    'closeToTray',
    'launchAtStartup',
    'miniModeStyle',
    'trayCountdown',
    'hardModeDefault',
    'foregroundTimerServiceEnabled',
    'tourDone',
    'supabaseUrl',
    'supabaseAnonKey',
    'syncUserId',
    'pomodoroMigrated',
    'onboardingDone',
    'appLockEnabled',
    'e2eeEnabled',
    'lastCloudSyncAt',
    'bottomTabOrder',
    'hiddenBottomTabs',
  };

  static const Set<String> secretFields = {
    'pinHash',
    'e2eePassphrase',
    'notionToken',
    'notionDatabaseId',
    'notionTasksDatabaseId',
  };

  static final Map<String, SettingsSyncBucket> fieldBuckets = Map.unmodifiable({
    for (final k in syncedPrefsFields) k: SettingsSyncBucket.syncedPrefs,
    for (final k in walletFields) k: SettingsSyncBucket.wallet,
    for (final k in deviceLocalFields) k: SettingsSyncBucket.deviceLocal,
    for (final k in secretFields) k: SettingsSyncBucket.secret,
  });

  static SettingsSyncBucket? bucketOf(String fieldName) =>
      fieldBuckets[fieldName];

  /// Extracts only [SettingsSyncBucket.syncedPrefs] fields for cloud upload.
  static Map<String, dynamic> toSyncedPrefsJson(AppSettings settings) {
    final full = settings.toJson();
    return {
      for (final key in syncedPrefsFields) key: full[key],
    };
  }

  /// Extracts only [SettingsSyncBucket.wallet] fields for cloud upload.
  static Map<String, dynamic> toWalletJson(AppSettings settings) {
    final full = settings.toJson();
    return {
      for (final key in walletFields) key: full[key],
    };
  }

  /// Merges remote `synced_prefs` and `wallet` payloads into [local].
  ///
  /// Rules:
  /// - `synced_prefs`: last-write-wins when `remotePrefsUpdatedAt > localPrefsUpdatedAt`.
  /// - `wallet.ownedShopItems`: set union (order-preserving, deduplicated).
  /// - `wallet.bonusXp`, `wallet.spentXp`, `wallet.totalPomodoros`: `max`.
  /// - `wallet.streakFreezes`: last-write-wins when `remoteWalletUpdatedAt > localWalletUpdatedAt`.
  /// - `device_local` and `secret` fields are never read from remote payloads.
  static AppSettings mergeRemote({
    required AppSettings local,
    Map<String, dynamic>? remotePrefs,
    int? remotePrefsUpdatedAt,
    int localPrefsUpdatedAt = 0,
    Map<String, dynamic>? remoteWallet,
    int? remoteWalletUpdatedAt,
    int localWalletUpdatedAt = 0,
  }) {
    final merged = local.toJson();

    final applyRemotePrefs = remotePrefs != null &&
        remotePrefsUpdatedAt != null &&
        remotePrefsUpdatedAt > localPrefsUpdatedAt;
    if (applyRemotePrefs) {
      for (final key in syncedPrefsFields) {
        if (!remotePrefs.containsKey(key)) continue;
        final value = remotePrefs[key];
        final current = merged[key];
        if (_isCompatibleValue(current, value)) {
          merged[key] = value is num && current is int ? value.toInt() : value;
        }
      }
    }

    if (remoteWallet != null) {
      final remoteOwnedRaw = remoteWallet['ownedShopItems'];
      if (remoteOwnedRaw is List) {
        final union = <String>{
          ...local.ownedShopItems,
          ...remoteOwnedRaw.whereType<String>(),
        };
        merged['ownedShopItems'] = union.toList();
      }

      for (final key in const ['bonusXp', 'spentXp', 'totalPomodoros']) {
        final remoteNum = remoteWallet[key];
        if (remoteNum is num) {
          final currentInt = (merged[key] as num?)?.toInt() ?? 0;
          merged[key] = math.max(currentInt, remoteNum.toInt());
        }
      }

      final applyRemoteFreezes = remoteWalletUpdatedAt != null &&
          remoteWalletUpdatedAt > localWalletUpdatedAt &&
          remoteWallet['streakFreezes'] is num;
      if (applyRemoteFreezes) {
        merged['streakFreezes'] =
            (remoteWallet['streakFreezes'] as num).toInt();
      }
    }

    return AppSettings.fromJson(merged);
  }

  static bool _isCompatibleValue(dynamic current, dynamic candidate) {
    if (current is String) return candidate is String;
    if (current is bool) return candidate is bool;
    if (current is num) return candidate is num;
    if (current is List) return candidate is List;
    return false;
  }
}
