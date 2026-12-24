import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../platform/sync_stamp_store.dart';
import 'app_log.dart';

/// [SyncStampStore] backed by SharedPreferences.
///
/// The stamps live beside the settings they describe, and [clear] runs with
/// the rest of the local preferences on a reset: a fresh install that kept old
/// fingerprints would think nothing changed and never upload its defaults.
class SharedPreferencesSyncStampStore implements SyncStampStore {
  const SharedPreferencesSyncStampStore();

  static const String storageKey = 'saaty_sync_stamps_v1';

  @override
  Future<SyncStamps> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return SyncStamps.empty;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return SyncStamps.empty;
      return SyncStamps.fromJson(decoded);
    } catch (e, st) {
      logError('loadSyncStamps', e, st);
      return SyncStamps.empty;
    }
  }

  @override
  Future<void> save(SyncStamps stamps) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(stamps.toJson()));
    } catch (e, st) {
      logError('saveSyncStamps', e, st);
    }
  }

  @override
  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (e, st) {
      logError('clearSyncStamps', e, st);
    }
  }
}
