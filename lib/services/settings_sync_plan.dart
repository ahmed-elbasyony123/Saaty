import 'dart:convert';

import '../models/app_models.dart';
import 'settings_sync_codec.dart';

/// What one device should send and keep for the prefs/wallet row.
///
/// The server row carries two independent stamps so a wallet change on the
/// phone cannot make an older prefs blob win on the desktop.
class SettingsSyncPlan {
  const SettingsSyncPlan({
    required this.settings,
    required this.prefs,
    required this.wallet,
    required this.prefsUpdatedAt,
    required this.walletUpdatedAt,
    required this.push,
    required this.appliedRemote,
  });

  /// Local settings after merging anything that came down.
  final AppSettings settings;

  /// Payloads for the server row: `syncedPrefs` fields only in [prefs],
  /// `wallet` fields only in [wallet]. `device_local` and `secret` fields
  /// never enter either map.
  final Map<String, dynamic> prefs;
  final Map<String, dynamic> wallet;

  /// Stamps this device now claims for each payload.
  final int prefsUpdatedAt;
  final int walletUpdatedAt;

  /// Whether the server row must be written.
  final bool push;

  /// Whether the merge changed anything locally.
  final bool appliedRemote;

  /// Fingerprints to store as "what this device last synced".
  String get prefsDigest => digestOf(prefs);
  String get walletDigest => digestOf(wallet);

  /// Canonical JSON, so the same payload always produces the same fingerprint.
  static String digestOf(Map<String, dynamic> payload) {
    final keys = payload.keys.toList()..sort();
    return jsonEncode({for (final key in keys) key: payload[key]});
  }

  /// Decides one round of prefs/wallet sync.
  ///
  /// A device only claims a fresh stamp for a payload whose content changed
  /// since the previous sync; otherwise it keeps the stamp it already had.
  /// That is what makes the stamp comparison against the server meaningful:
  /// a device that never edits its settings never wins.
  ///
  /// [lastPrefsDigest] and [lastWalletDigest] are the fingerprints stored after
  /// the previous sync; [localPrefsUpdatedAt] and [localWalletUpdatedAt] are
  /// the stamps stored alongside them.
  static SettingsSyncPlan plan({
    required AppSettings local,
    required Map<String, dynamic>? remoteRow,
    required int? localPrefsUpdatedAt,
    required String? lastPrefsDigest,
    required int? localWalletUpdatedAt,
    required String? lastWalletDigest,
    required int now,
  }) {
    final localPrefs = SettingsSyncCodec.toSyncedPrefsJson(local);
    final localWallet = SettingsSyncCodec.toWalletJson(local);

    var prefsStamp = localPrefsUpdatedAt ?? 0;
    final localPrefsChanged = remoteRow == null ||
        (lastPrefsDigest != null && digestOf(localPrefs) != lastPrefsDigest);
    if (localPrefsChanged) prefsStamp = now;
    var walletStamp = localWalletUpdatedAt ?? 0;
    final localWalletChanged = remoteRow == null ||
        (lastWalletDigest != null && digestOf(localWallet) != lastWalletDigest);
    if (localWalletChanged) walletStamp = now;

    final remotePrefsStamp = (remoteRow?['prefs_updated_at'] as num?)?.toInt();
    final remoteWalletStamp =
        (remoteRow?['wallet_updated_at'] as num?)?.toInt();
    final remotePrefs = _asMap(remoteRow?['prefs']);
    final remoteWallet = _asMap(remoteRow?['wallet']);

    final merged = SettingsSyncCodec.mergeRemote(
      local: local,
      remotePrefs: remotePrefs,
      remotePrefsUpdatedAt: remotePrefsStamp,
      localPrefsUpdatedAt: prefsStamp,
      remoteWallet: remoteWallet,
      remoteWalletUpdatedAt: remoteWalletStamp,
      localWalletUpdatedAt: walletStamp,
    );

    final prefs = SettingsSyncCodec.toSyncedPrefsJson(merged);
    final wallet = SettingsSyncCodec.toWalletJson(merged);

    final remotePrefsWon = remotePrefs != null &&
        remotePrefsStamp != null &&
        remotePrefsStamp > prefsStamp;
    if (remotePrefsWon) prefsStamp = remotePrefsStamp;

    // The wallet merge is not last-write-wins: a union of owned items or a
    // higher lifetime total is content the server does not have yet, so this
    // device sends it back under a fresh stamp. When the merged wallet already
    // matches the server's there is nothing to send and no churn.
    final walletNeedsPush = remoteWallet == null ||
        digestOf(remoteWallet) != digestOf(wallet);
    if (walletNeedsPush) walletStamp = now;

    final push = remoteRow == null ||
        walletNeedsPush ||
        prefsStamp > (remotePrefsStamp ?? 0);

    return SettingsSyncPlan(
      settings: merged,
      prefs: prefs,
      wallet: wallet,
      prefsUpdatedAt: prefsStamp,
      walletUpdatedAt: walletStamp,
      push: push,
      appliedRemote: remotePrefsWon ||
          digestOf(wallet) != digestOf(localWallet),
    );
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }
}
