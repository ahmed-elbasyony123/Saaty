import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_log.dart';
import 'reminder_scheduler.dart';

/// Device-local memory of the last slot fired for each [ReminderKind].
///
/// Deliberately not an `AppSettings` field: `SettingsSyncCodec` classifies every
/// settings field as synced, wallet, device-local or secret, and a dedupe key
/// that reached the cloud would silence the same reminder on the user's other
/// device. Keeping it in its own preference key means it never enters sync at
/// all, which is what the spec asks for (`lastFiredSlotKey` stays local).
abstract class ReminderDedupeStore {
  Future<Map<ReminderKind, String>> load();

  Future<void> save(Map<ReminderKind, String> keys);

  Future<void> clear();
}

/// Production store backed by `shared_preferences`.
class SharedPrefsReminderDedupeStore implements ReminderDedupeStore {
  const SharedPrefsReminderDedupeStore();

  static const String prefsKey = 'saaty_last_fired_slot_keys_v1';

  @override
  Future<Map<ReminderKind, String>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final keys = <ReminderKind, String>{};
      for (final kind in ReminderKind.values) {
        final value = decoded[kind.id];
        if (value is String && value.isNotEmpty) keys[kind] = value;
      }
      return keys;
    } catch (e, st) {
      logError('loadReminderDedupe', e, st);
      return {};
    }
  }

  @override
  Future<void> save(Map<ReminderKind, String> keys) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefsKey,
        jsonEncode({for (final entry in keys.entries) entry.key.id: entry.value}),
      );
    } catch (e, st) {
      logError('saveReminderDedupe', e, st);
    }
  }

  @override
  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(prefsKey);
    } catch (e, st) {
      logError('clearReminderDedupe', e, st);
    }
  }
}

/// Pure-Dart store for tests and for graphs that must not touch the device.
class InMemoryReminderDedupeStore implements ReminderDedupeStore {
  InMemoryReminderDedupeStore([Map<ReminderKind, String>? initial])
      : keys = {...?initial};

  Map<ReminderKind, String> keys;
  int saveCount = 0;

  @override
  Future<Map<ReminderKind, String>> load() async => Map.of(keys);

  @override
  Future<void> save(Map<ReminderKind, String> keys) async {
    this.keys = Map.of(keys);
    saveCount++;
  }

  @override
  Future<void> clear() async {
    keys = {};
  }
}
