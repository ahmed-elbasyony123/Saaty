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

  /// The goal-deadline keys (`<goalId>:<yyyy-mm-dd>`) already fired here.
  ///
  /// A second set beside the per-kind map: one key per kind cannot say which
  /// goal fired, and two goals due the same day must both fire (#99).
  Future<Set<String>> loadGoalDeadlineKeys();

  Future<void> saveGoalDeadlineKeys(Set<String> keys);

  Future<void> clear();
}

/// Production store backed by `shared_preferences`.
class SharedPrefsReminderDedupeStore implements ReminderDedupeStore {
  const SharedPrefsReminderDedupeStore();

  static const String prefsKey = 'saaty_last_fired_slot_keys_v1';

  /// Sibling key for the goal-deadline set. Deliberately a second key rather
  /// than a new shape inside [prefsKey]: a value written by an older build
  /// keeps loading exactly as it always did.
  static const String goalPrefsKey = 'saaty_last_fired_goal_deadline_keys_v1';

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
  Future<Set<String>> loadGoalDeadlineKeys() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(goalPrefsKey);
      if (raw == null) return <String>{};
      return raw.where((k) => k.isNotEmpty).toSet();
    } catch (e, st) {
      logError('loadGoalDeadlineDedupe', e, st);
      return <String>{};
    }
  }

  @override
  Future<void> saveGoalDeadlineKeys(Set<String> keys) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = keys.toList()..sort();
      await prefs.setStringList(goalPrefsKey, sorted);
    } catch (e, st) {
      logError('saveGoalDeadlineDedupe', e, st);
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
      await prefs.remove(goalPrefsKey);
    } catch (e, st) {
      logError('clearReminderDedupe', e, st);
    }
  }
}

/// Pure-Dart store for tests and for graphs that must not touch the device.
class InMemoryReminderDedupeStore implements ReminderDedupeStore {
  InMemoryReminderDedupeStore([
    Map<ReminderKind, String>? initial,
    Set<String>? initialGoalKeys,
  ])  : keys = {...?initial},
        goalKeys = {...?initialGoalKeys};

  Map<ReminderKind, String> keys;

  /// Goal-deadline keys already fired, mirroring the prefs-backed store.
  Set<String> goalKeys;

  int saveCount = 0;
  int goalSaveCount = 0;

  @override
  Future<Map<ReminderKind, String>> load() async => Map.of(keys);

  @override
  Future<Set<String>> loadGoalDeadlineKeys() async => {...goalKeys};

  @override
  Future<void> saveGoalDeadlineKeys(Set<String> keys) async {
    goalKeys = {...keys};
    goalSaveCount++;
  }

  @override
  Future<void> save(Map<ReminderKind, String> keys) async {
    this.keys = Map.of(keys);
    saveCount++;
  }

  @override
  Future<void> clear() async {
    keys = {};
    goalKeys = {};
  }
}
