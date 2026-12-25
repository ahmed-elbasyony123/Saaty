import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/settings_sync_codec.dart';
import 'package:saaty_journal/services/settings_sync_plan.dart';

/// Settings with a recognisable value in every bucket, so a leak of the
/// device-local or secret buckets into a payload shows up as a failure.
AppSettings _settings({
  String displayName = 'أحمد',
  int focusMinutes = 25,
  int bonusXp = 0,
  int spentXp = 0,
  int totalPomodoros = 0,
  int streakFreezes = 1,
  List<String> ownedShopItems = const [],
  String passphrase = '',
}) =>
    AppSettings(
      displayName: displayName,
      focusMinutes: focusMinutes,
      bonusXp: bonusXp,
      spentXp: spentXp,
      totalPomodoros: totalPomodoros,
      streakFreezes: streakFreezes,
      ownedShopItems: ownedShopItems,
      e2eeEnabled: passphrase.isNotEmpty,
      e2eePassphrase: passphrase,
      darkMode: true,
      doubleTapToAmoled: true,
      notionToken: 'secret-notion-token',
      supabaseAnonKey: 'secret-anon-key',
      syncUserId: 'user-1',
    );

/// The stamps a device would hold right after syncing [settings] at [at].
typedef _Stamps = ({
  int prefsUpdatedAt,
  String prefsDigest,
  int walletUpdatedAt,
  String walletDigest,
});

_Stamps _stampsFor(AppSettings settings, int at) => (
      prefsUpdatedAt: at,
      prefsDigest:
          SettingsSyncPlan.digestOf(SettingsSyncCodec.toSyncedPrefsJson(settings)),
      walletUpdatedAt: at,
      walletDigest:
          SettingsSyncPlan.digestOf(SettingsSyncCodec.toWalletJson(settings)),
    );

Map<String, dynamic> _remoteRow({
  required AppSettings mirrored,
  int prefsUpdatedAt = 0,
  int walletUpdatedAt = 0,
  Map<String, dynamic>? prefs,
  Map<String, dynamic>? wallet,
}) =>
    {
      'user_id': 'user-1',
      'prefs': prefs ?? SettingsSyncCodec.toSyncedPrefsJson(mirrored),
      'wallet': wallet ?? SettingsSyncCodec.toWalletJson(mirrored),
      'prefs_updated_at': prefsUpdatedAt,
      'wallet_updated_at': walletUpdatedAt,
    };

SettingsSyncPlan _plan({
  required AppSettings local,
  required Map<String, dynamic>? remoteRow,
  required _Stamps stamps,
  required int now,
}) =>
    SettingsSyncPlan.plan(
      local: local,
      remoteRow: remoteRow,
      localPrefsUpdatedAt: stamps.prefsUpdatedAt,
      lastPrefsDigest: stamps.prefsDigest,
      localWalletUpdatedAt: stamps.walletUpdatedAt,
      lastWalletDigest: stamps.walletDigest,
      now: now,
    );

void main() {
  group('SettingsSyncPlan payloads', () {
    test('a first sync uploads only the synced prefs and wallet buckets', () {
      final plan = SettingsSyncPlan.plan(
        local: _settings(ownedShopItems: const ['hat'], bonusXp: 40),
        remoteRow: null,
        localPrefsUpdatedAt: null,
        lastPrefsDigest: null,
        localWalletUpdatedAt: null,
        lastWalletDigest: null,
        now: 1000,
      );

      expect(plan.push, isTrue);
      expect(plan.prefs.keys.toSet(), SettingsSyncCodec.syncedPrefsFields);
      expect(plan.wallet.keys.toSet(), SettingsSyncCodec.walletFields);

      // Nothing device-local and nothing secret may leave the device.
      for (final field in SettingsSyncCodec.deviceLocalFields) {
        expect(plan.prefs.containsKey(field), isFalse, reason: field);
        expect(plan.wallet.containsKey(field), isFalse, reason: field);
      }
      for (final field in SettingsSyncCodec.secretFields) {
        expect(plan.prefs.containsKey(field), isFalse, reason: field);
        expect(plan.wallet.containsKey(field), isFalse, reason: field);
      }
    });

    test('an edited device claims a fresh stamp and its payload wins', () {
      final before = _settings();
      final plan = _plan(
        local: _settings(displayName: 'أحمد الجديد'),
        remoteRow: _remoteRow(mirrored: before, prefsUpdatedAt: 500),
        stamps: _stampsFor(before, 500),
        now: 900,
      );

      expect(plan.prefsUpdatedAt, 900);
      expect(plan.push, isTrue);
      // The local edit is newer than the server copy, so it survives.
      expect(plan.settings.displayName, 'أحمد الجديد');
      expect(plan.settings.focusMinutes, 25);
    });

    test('an untouched device never wins, so the server copy is applied', () {
      final local = _settings(displayName: 'اسم قديم');
      final plan = _plan(
        local: local,
        remoteRow: _remoteRow(
          mirrored: local,
          prefs: {'displayName': 'اسم جديد', 'focusMinutes': 50},
          prefsUpdatedAt: 800,
        ),
        stamps: _stampsFor(local, 500),
        now: 900,
      );

      expect(plan.prefsUpdatedAt, 800);
      expect(plan.appliedRemote, isTrue);
      expect(plan.settings.displayName, 'اسم جديد');
      expect(plan.settings.focusMinutes, 50);
      expect(plan.push, isFalse);
    });

    test('a remote payload cannot smuggle device-local or secret fields', () {
      final local = _settings(passphrase: 'كلمة');
      final plan = _plan(
        local: local,
        remoteRow: _remoteRow(
          mirrored: local,
          prefs: {
            'displayName': 'اسم جديد',
            'darkMode': false,
            'doubleTapToAmoled': false,
            'e2eeEnabled': false,
            'pinHash': 'hash-from-another-device',
            'notionToken': 'token-from-another-device',
            'supabaseAnonKey': 'key-from-another-device',
          },
          prefsUpdatedAt: 800,
        ),
        stamps: _stampsFor(local, 500),
        now: 900,
      );

      expect(plan.settings.displayName, 'اسم جديد');
      expect(plan.settings.darkMode, isTrue);
      expect(plan.settings.doubleTapToAmoled, isTrue);
      expect(plan.settings.e2eeEnabled, isTrue);
      expect(plan.settings.pinHash, isNot('hash-from-another-device'));
      expect(plan.settings.notionToken, isNot('token-from-another-device'));
      expect(plan.settings.supabaseAnonKey, isNot('key-from-another-device'));
    });
  });

  group('SettingsSyncPlan wallet merge', () {
    test('union of owned items and max of the lifetime totals', () {
      final local = _settings(
        ownedShopItems: const ['hat'],
        bonusXp: 40,
        totalPomodoros: 10,
        streakFreezes: 1,
      );
      final plan = _plan(
        local: local,
        remoteRow: _remoteRow(
          mirrored: local,
          wallet: {
            'ownedShopItems': ['cape', 'hat'],
            'bonusXp': 90,
            'spentXp': 30,
            'totalPomodoros': 4,
            'streakFreezes': 2,
          },
          walletUpdatedAt: 800,
        ),
        stamps: _stampsFor(local, 500),
        now: 900,
      );

      expect(plan.settings.ownedShopItems.toSet(), {'hat', 'cape'});
      expect(plan.settings.bonusXp, 90);
      expect(plan.settings.spentXp, 30);
      expect(plan.settings.totalPomodoros, 10);
      // The remote wallet stamp is newer, so it owns streakFreezes.
      expect(plan.settings.streakFreezes, 2);
      // The merged wallet holds more than the server did, so it goes back up.
      expect(plan.push, isTrue);
      expect(plan.walletUpdatedAt, 900);
    });

    test('a wallet the server already has needs no push', () {
      final local = _settings(ownedShopItems: const ['hat'], bonusXp: 40);
      final plan = _plan(
        local: local,
        remoteRow: _remoteRow(
          mirrored: local,
          prefsUpdatedAt: 500,
          walletUpdatedAt: 700,
        ),
        stamps: _stampsFor(local, 500),
        now: 900,
      );

      expect(plan.push, isFalse);
      expect(plan.appliedRemote, isFalse);
      expect(plan.walletUpdatedAt, 500);
    });
  });

  group('SettingsSyncPlan convergence', () {
    test('a round that only pulls leaves the next round quiet', () {
      final local = _settings(displayName: 'اسم قديم');
      final first = _plan(
        local: local,
        remoteRow: _remoteRow(
          mirrored: local,
          prefs: {'displayName': 'اسم جديد'},
          prefsUpdatedAt: 800,
        ),
        stamps: _stampsFor(local, 500),
        now: 900,
      );
      expect(first.appliedRemote, isTrue);
      expect(first.settings.displayName, 'اسم جديد');

      final second = _plan(
        local: first.settings,
        remoteRow: _remoteRow(
          mirrored: first.settings,
          prefsUpdatedAt: first.prefsUpdatedAt,
          walletUpdatedAt: first.walletUpdatedAt,
        ),
        stamps: (
          prefsUpdatedAt: first.prefsUpdatedAt,
          prefsDigest: first.prefsDigest,
          walletUpdatedAt: first.walletUpdatedAt,
          walletDigest: first.walletDigest,
        ),
        now: 1200,
      );

      expect(second.push, isFalse);
      expect(second.appliedRemote, isFalse);
      expect(second.prefsUpdatedAt, first.prefsUpdatedAt);
    });

    test('a fresh second device pulls remote prefs and streakFreezes instead of overwriting', () {
      final defaults = AppSettings();
      final remote = _settings(
        displayName: 'أحمد من الموبايل',
        focusMinutes: 45,
        streakFreezes: 3,
      );
      final plan = SettingsSyncPlan.plan(
        local: defaults,
        remoteRow: _remoteRow(
          mirrored: remote,
          prefsUpdatedAt: 500,
          walletUpdatedAt: 500,
        ),
        localPrefsUpdatedAt: null,
        lastPrefsDigest: null,
        localWalletUpdatedAt: null,
        lastWalletDigest: null,
        now: 1000,
      );

      expect(plan.appliedRemote, isTrue);
      expect(plan.settings.displayName, 'أحمد من الموبايل');
      expect(plan.settings.focusMinutes, 45);
      expect(plan.settings.streakFreezes, 3);
      expect(plan.push, isFalse);
    });

    test('a payload fingerprint ignores key order but not values', () {
      expect(
        SettingsSyncPlan.digestOf({'b': 1, 'a': 2}),
        SettingsSyncPlan.digestOf({'a': 2, 'b': 1}),
      );
      expect(
        SettingsSyncPlan.digestOf({'a': 2}),
        isNot(SettingsSyncPlan.digestOf({'a': 3})),
      );
    });
  });
}
