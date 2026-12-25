import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/settings_sync_codec.dart';

void main() {
  group('SettingsSyncCodec field classification', () {
    test('every AppSettings field belongs to exactly one disjoint bucket', () {
      final allModelFields = AppSettings().toJson().keys.toSet();

      final buckets = <String, Set<String>>{
        'syncedPrefs': SettingsSyncCodec.syncedPrefsFields,
        'wallet': SettingsSyncCodec.walletFields,
        'deviceLocal': SettingsSyncCodec.deviceLocalFields,
        'secret': SettingsSyncCodec.secretFields,
      };

      // Verify pairwise disjointness.
      final seen = <String, String>{};
      for (final entry in buckets.entries) {
        for (final field in entry.value) {
          expect(
            seen.containsKey(field),
            isFalse,
            reason:
                'Field "$field" appears in both "${seen[field]}" and "${entry.key}"',
          );
          seen[field] = entry.key;
        }
      }

      // Verify exact coverage: no missing fields and no stale fields.
      final union = seen.keys.toSet();
      expect(
        allModelFields.difference(union),
        isEmpty,
        reason: 'Unclassified AppSettings fields found',
      );
      expect(
        union.difference(allModelFields),
        isEmpty,
        reason: 'SettingsSyncCodec references unknown AppSettings fields',
      );

      // Verify bucketOf lookup matches every field.
      expect(
        SettingsSyncCodec.fieldBuckets.length,
        allModelFields.length,
      );
      for (final field in SettingsSyncCodec.secretFields) {
        expect(SettingsSyncCodec.bucketOf(field), SettingsSyncBucket.secret);
      }
      for (final field in SettingsSyncCodec.deviceLocalFields) {
        expect(
          SettingsSyncCodec.bucketOf(field),
          SettingsSyncBucket.deviceLocal,
        );
      }
      for (final field in SettingsSyncCodec.walletFields) {
        expect(SettingsSyncCodec.bucketOf(field), SettingsSyncBucket.wallet);
      }
      for (final field in SettingsSyncCodec.syncedPrefsFields) {
        expect(
          SettingsSyncCodec.bucketOf(field),
          SettingsSyncBucket.syncedPrefs,
        );
      }
    });

    test('toSyncedPrefsJson and toWalletJson exclude all secret and device-local fields', () {
      final settings = AppSettings(
        displayName: 'أحمد',
        themeColorKey: 'indigo',
        focusMinutes: 45,
        ownedShopItems: const ['hat_1'],
        bonusXp: 300,
        spentXp: 50,
        totalPomodoros: 12,
        streakFreezes: 3,
        pinHash: 'hash_secret',
        e2eePassphrase: 'my_super_secret_passphrase',
        notionToken: 'ntn_secret_token',
        notionDatabaseId: 'db_secret_id',
        darkMode: true,
        supabaseUrl: 'https://custom.supabase.co',
        supabaseAnonKey: 'custom_anon_key',
        syncUserId: 'u_local_id',
        lastCloudSyncAt: 9999,
      );

      final prefsJson = SettingsSyncCodec.toSyncedPrefsJson(settings);
      final walletJson = SettingsSyncCodec.toWalletJson(settings);

      expect(prefsJson.keys.toSet(), SettingsSyncCodec.syncedPrefsFields);
      expect(walletJson.keys.toSet(), SettingsSyncCodec.walletFields);

      for (final forbidden in {
        ...SettingsSyncCodec.secretFields,
        ...SettingsSyncCodec.deviceLocalFields,
      }) {
        expect(prefsJson.containsKey(forbidden), isFalse);
        expect(walletJson.containsKey(forbidden), isFalse);
      }
      for (final walletKey in SettingsSyncCodec.walletFields) {
        expect(prefsJson.containsKey(walletKey), isFalse);
      }
      for (final prefKey in SettingsSyncCodec.syncedPrefsFields) {
        expect(walletJson.containsKey(prefKey), isFalse);
      }
    });
  });

  group('SettingsSyncCodec.mergeRemote', () {
    test('synced_prefs uses LWW and ignores secret/device-local keys', () {
      final local = AppSettings(
        displayName: 'محلي',
        focusMinutes: 50,
        recapHour: 21,
        checkinIntervalHours: 1,
        darkMode: true,
        pinHash: 'local_pin_hash',
        e2eePassphrase: 'local_e2ee_pass',
        notionToken: 'local_notion_token',
        notionDatabaseId: 'local_db_id',
        syncUserId: 'u_local',
        lastCloudSyncAt: 1234,
      );

      // Older remote timestamp must not overwrite local prefs.
      final keptLocal = SettingsSyncCodec.mergeRemote(
        local: local,
        remotePrefs: {
          'displayName': 'قديم',
          'focusMinutes': 25,
        },
        remotePrefsUpdatedAt: 100,
        localPrefsUpdatedAt: 200,
      );
      expect(keptLocal.displayName, 'محلي');
      expect(keptLocal.focusMinutes, 50);

      // Equal timestamp keeps local.
      final tieKeptLocal = SettingsSyncCodec.mergeRemote(
        local: local,
        remotePrefs: {'displayName': 'متعادل'},
        remotePrefsUpdatedAt: 200,
        localPrefsUpdatedAt: 200,
      );
      expect(tieKeptLocal.displayName, 'محلي');

      // Newer remote timestamp applies synced prefs only, normalizes bounds,
      // leaves untouched fields intact, and ignores forbidden keys.
      final merged = SettingsSyncCodec.mergeRemote(
        local: local,
        remotePrefs: {
          'displayName': 'سحابي',
          'focusMinutes': 40,
          'pomodoroRounds': 99, // clamped to 8
          'recapHour': 30, // clamped to 23
          'checkinIntervalHours': 5, // normalized to 1
          'avatarEmoji': 12345, // wrong type -> ignored
          'darkMode': false, // device_local -> ignored
          'pinHash': 'evil_pin', // secret -> ignored
          'e2eePassphrase': 'evil_pass', // secret -> ignored
          'notionToken': 'evil_token', // secret -> ignored
          'notionDatabaseId': 'evil_db', // secret -> ignored
          'syncUserId': 'u_evil', // device_local -> ignored
          'lastCloudSyncAt': 999999, // device_local -> ignored
          'bonusXp': 999999, // wrong bucket -> ignored
        },
        remotePrefsUpdatedAt: 300,
        localPrefsUpdatedAt: 200,
      );

      expect(merged.displayName, 'سحابي');
      expect(merged.focusMinutes, 40);
      expect(merged.pomodoroRounds, 8);
      expect(merged.recapHour, 23);
      expect(merged.checkinIntervalHours, 1);
      expect(merged.avatarEmoji, '🔥');
      expect(merged.darkMode, isTrue);
      expect(merged.pinHash, 'local_pin_hash');
      expect(merged.e2eePassphrase, 'local_e2ee_pass');
      expect(merged.notionToken, 'local_notion_token');
      expect(merged.notionDatabaseId, 'local_db_id');
      expect(merged.syncUserId, 'u_local');
      expect(merged.lastCloudSyncAt, 1234);
      expect(merged.bonusXp, 0);
    });

    test('wallet merges ownedShopItems by union, XP/pomodoros by max, streakFreezes by LWW', () {
      final local = AppSettings(
        ownedShopItems: const ['hat_a', 'bg_b'],
        bonusXp: 400,
        spentXp: 120,
        totalPomodoros: 30,
        streakFreezes: 3,
        pinHash: 'keep_me',
      );

      // Even with older wallet timestamp, union and max still apply;
      // streakFreezes stays local under LWW.
      final mergedOlder = SettingsSyncCodec.mergeRemote(
        local: local,
        remoteWallet: {
          'ownedShopItems': ['bg_b', 'hat_c'],
          'bonusXp': 250,
          'spentXp': 200,
          'totalPomodoros': 42,
          'streakFreezes': 0,
          'pinHash': 'evil',
          'darkMode': true,
        },
        remoteWalletUpdatedAt: 100,
        localWalletUpdatedAt: 200,
      );

      expect(mergedOlder.ownedShopItems, ['hat_a', 'bg_b', 'hat_c']);
      expect(mergedOlder.bonusXp, 400);
      expect(mergedOlder.spentXp, 200);
      expect(mergedOlder.totalPomodoros, 42);
      expect(mergedOlder.streakFreezes, 3);
      expect(mergedOlder.pinHash, 'keep_me');
      expect(mergedOlder.darkMode, isFalse);

      // With newer wallet timestamp, streakFreezes adopts remote value.
      final mergedNewer = SettingsSyncCodec.mergeRemote(
        local: local,
        remoteWallet: {
          'ownedShopItems': ['hat_c'],
          'bonusXp': 500,
          'spentXp': 100,
          'totalPomodoros': 10,
          'streakFreezes': 1,
        },
        remoteWalletUpdatedAt: 300,
        localWalletUpdatedAt: 200,
      );

      expect(mergedNewer.ownedShopItems, ['hat_a', 'bg_b', 'hat_c']);
      expect(mergedNewer.bonusXp, 500);
      expect(mergedNewer.spentXp, 120);
      expect(mergedNewer.totalPomodoros, 30);
      expect(mergedNewer.streakFreezes, 1);
    });
  });

  group('overtimeEnabled', () {
    test('is a synced preference, beside the Pomodoro lengths', () {
      expect(
        SettingsSyncCodec.bucketOf('overtimeEnabled'),
        SettingsSyncBucket.syncedPrefs,
      );
      final prefs = SettingsSyncCodec.toSyncedPrefsJson(
        AppSettings(overtimeEnabled: false),
      );
      expect(prefs['overtimeEnabled'], isFalse);
    });

    test('defaults on, and survives a round trip both ways', () {
      expect(AppSettings().overtimeEnabled, isTrue);

      final off = AppSettings(overtimeEnabled: false);
      expect(AppSettings.fromJson(off.toJson()).overtimeEnabled, isFalse);
      expect(AppSettings.fromJson(AppSettings().toJson()).overtimeEnabled, isTrue);
      // A settings blob written before the field existed keeps the default.
      expect(
        AppSettings.fromJson({'focusMinutes': 40}).overtimeEnabled,
        isTrue,
      );
    });
  });
}
