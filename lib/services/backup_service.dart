import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/app_models.dart';
import '../platform/platform.dart';
import 'app_log.dart';
import 'backup_transfer_service.dart';
import 'database_service.dart';
import 'quiet_window_service.dart';
import 'settings_service.dart';
import 'taxonomy_service.dart';

class BackupService {
  /// Builds the backup map. Pure: used by export and by tests.
  static Map<String, dynamic> buildBackupPayload({
    required AppSettings settings,
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required List<HealthLog> health,
    required List<CategoryDef> categories,
    required List<TagDef> tags,
    required List<QuietWindow> quietWindows,
    List<PomodoroSession> pomodoroSessions = const [],
    List<Countdown> countdowns = const [],
    List<Habit> habits = const [],
    List<HabitCheckin> habitCheckins = const [],
    DateTime? exportedAt,
  }) {
    // Never write secrets to the shared backup (PIN hash, encryption
    // passphrase, Notion token, account sync id).
    final safeSettings = Map<String, dynamic>.from(settings.toJson())
      ..remove('pinHash')
      ..remove('e2eePassphrase')
      ..remove('notionToken')
      ..remove('syncUserId')
      ..remove('supabaseUrl')
      ..remove('supabaseAnonKey');

    return {
      'app': 'saaty',
      // The payload carries the v17 telemetry columns through `toDbMap`.
      // Restoring it on a build that predates them drops them silently, which
      // is why the version is written down rather than assumed.
      'version': '17.0',
      'exportedAt': (exportedAt ?? DateTime.now()).toIso8601String(),
      'secretsExcluded': true,
      'settings': safeSettings,
      'entries': entries.map((e) => e.toDbMap()).toList(),
      'goals': goals.map((g) {
        return {
          ...g.toDbMap(),
          'milestones': g.milestones.map((m) => m.toDbMap()).toList(),
        };
      }).toList(),
      'health_logs': health.map((h) => h.toDbMap()).toList(),
      'categories': categories.map((c) => c.toJson()).toList(),
      'tags': tags.map((t) => t.toJson()).toList(),
      'quiet_windows': quietWindows.map((w) => w.toJson()).toList(),
      'pomodoro_sessions': pomodoroSessions.map((p) => p.toDbMap()).toList(),
      'countdowns': countdowns.map((c) => c.toDbMap()).toList(),
      'habits': habits.map((h) => h.toDbMap()).toList(),
      'habit_checkins': habitCheckins.map((c) => c.toDbMap()).toList(),
    };
  }

  static List<CategoryDef> categoriesFromBackup(Map<String, dynamic> data) {
    final raw = data['categories'];
    if (raw is! List) return [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(CategoryDef.fromJson)
        .where((c) => c.name.trim().isNotEmpty)
        .toList();
  }

  static List<TagDef> tagsFromBackup(Map<String, dynamic> data) {
    final raw = data['tags'];
    if (raw is! List) return [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(TagDef.fromJson)
        .where((t) => t.label.trim().isNotEmpty)
        .toList();
  }

  static List<QuietWindow> quietWindowsFromBackup(Map<String, dynamic> data) {
    final raw = data['quiet_windows'];
    if (raw is! List) return [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(QuietWindow.fromJson)
        .where((w) => w.id.isNotEmpty)
        .toList();
  }

  static Future<String> exportAllToJson(AppSettings settings) async {
    final entries = await DatabaseService.instance.getAllEntries();
    final goals = await DatabaseService.instance.getAllGoals();
    final health = await DatabaseService.instance.getAllHealthLogs();
    final categories = await TaxonomyService.loadCategories();
    final tags = await TaxonomyService.loadTags(categories);
    final quietWindows = await QuietWindowService.instance.load();
    final pomodoroSessions =
        await DatabaseService.instance.getAllPomodoroSessions();
    final countdowns = await DatabaseService.instance.getAllCountdowns();
    final habits = await DatabaseService.instance.getAllHabits();
    final habitCheckins = await DatabaseService.instance.getAllHabitCheckins();
    final payload = buildBackupPayload(
      settings: settings,
      entries: entries,
      goals: goals,
      health: health,
      categories: categories,
      tags: tags,
      quietWindows: quietWindows,
      pomodoroSessions: pomodoroSessions,
      countdowns: countdowns,
      habits: habits,
      habitCheckins: habitCheckins,
    );
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Future<void> shareBackup(AppSettings settings) async {
    final jsonStr = await exportAllToJson(settings);
    if (!AppDependencies.current.capabilities.isDesktop) {
      await Clipboard.setData(ClipboardData(text: jsonStr));
    }
    await AppDependencies.current.files.shareText(
      jsonStr,
      subject: 'نسخة احتياطية — تطبيق ساعتي',
    );
  }

  /// Desktop save of the same JSON the share path produces, written through a
  /// native Save File dialog (#37).
  static Future<({bool ok, bool cancelled, String message})> saveBackupToFile(
    AppSettings settings,
  ) async {
    final jsonStr = await exportAllToJson(settings);
    final res =
        await BackupTransferService(AppDependencies.current.files).saveJson(
      jsonStr,
    );
    return (ok: res.ok, cancelled: res.cancelled, message: res.message);
  }

  /// Desktop restore from a picked `.json` file (#37). A cancelled dialog
  /// leaves the database untouched and says so.
  static Future<({bool ok, String message, AppSettings? settings})>
      restoreFromFile() async {
    final raw =
        await BackupTransferService(AppDependencies.current.files).pickJson();
    if (raw == null) {
      return (
        ok: false,
        message: 'مفيش ملف JSON اتفتح — البيانات زي ما هي.',
        settings: null,
      );
    }
    return restoreFromJson(raw);
  }

  static Future<({bool ok, String message, AppSettings? settings})> restoreFromJson(
    String rawJson,
  ) async {
    try {
      final data = jsonDecode(rawJson.trim()) as Map<String, dynamic>;
      if (data['app'] != 'saaty') {
        return (ok: false, message: 'الملف غير صالح — ليس نسخة احتياطية من ساعتي', settings: null);
      }

      AppSettings? restoredSettings;
      if (data['settings'] is Map<String, dynamic>) {
        final current = await SettingsService().loadSettings();
        final parsed =
            AppSettings.fromJson(data['settings'] as Map<String, dynamic>);
        // Keep this device's secrets and sync id. Backups never carry them.
        restoredSettings = parsed.copyWith(
          syncUserId: current.syncUserId,
          pinHash: current.pinHash,
          e2eePassphrase: current.e2eePassphrase,
          notionToken: current.notionToken,
          supabaseUrl: current.supabaseUrl,
          supabaseAnonKey: current.supabaseAnonKey,
        );
        await SettingsService().saveSettings(restoredSettings);
      }

      int entryCount = 0;
      if (data['entries'] is List) {
        for (final item in (data['entries'] as List)) {
          if (item is Map<String, dynamic>) {
            await DatabaseService.instance.upsertEntry(JournalEntry.fromDbMap(item));
            entryCount++;
          }
        }
      }

      int goalCount = 0;
      if (data['goals'] is List) {
        for (final item in (data['goals'] as List)) {
          if (item is Map<String, dynamic>) {
            final msList = <GoalMilestone>[];
            if (item['milestones'] is List) {
              for (final m in (item['milestones'] as List)) {
                if (m is Map<String, dynamic>) {
                  msList.add(GoalMilestone.fromDbMap(m));
                }
              }
            }
            await DatabaseService.instance.upsertGoal(
              Goal.fromDbMap(item, milestones: msList),
            );
            goalCount++;
          }
        }
      }

      if (data['pomodoro_sessions'] is List) {
        for (final item in (data['pomodoro_sessions'] as List)) {
          if (item is Map<String, dynamic>) {
            await DatabaseService.instance.insertPomodoroSession(
              PomodoroSession.fromDbMap(item),
            );
          }
        }
      }

      // A backup written before the countdown existed has no key at all: it
      // restores with none rather than failing.
      if (data['countdowns'] is List) {
        for (final item in (data['countdowns'] as List)) {
          if (item is Map<String, dynamic>) {
            await DatabaseService.instance.upsertCountdown(
              Countdown.fromDbMap(item),
            );
          }
        }
      }

      // Habits and their check-ins (#103). A backup written before them has
      // neither key and restores with none, exactly like the countdown.
      if (data['habits'] is List) {
        for (final item in (data['habits'] as List)) {
          if (item is Map<String, dynamic>) {
            await DatabaseService.instance.upsertHabit(Habit.fromDbMap(item));
          }
        }
      }
      if (data['habit_checkins'] is List) {
        for (final item in (data['habit_checkins'] as List)) {
          if (item is Map<String, dynamic>) {
            await DatabaseService.instance.upsertHabitCheckin(
              HabitCheckin.fromDbMap(item),
            );
          }
        }
      }

      if (data['health_logs'] is List) {
        for (final item in (data['health_logs'] as List)) {
          if (item is Map<String, dynamic>) {
            await DatabaseService.instance.upsertHealthLog(HealthLog.fromDbMap(item));
          }
        }
      }

      final categories = categoriesFromBackup(data);
      if (categories.isNotEmpty) {
        await TaxonomyService.saveCategories(categories);
      }
      final tags = tagsFromBackup(data);
      if (tags.isNotEmpty) {
        await TaxonomyService.saveTags(tags);
      }
      final quietWindows = quietWindowsFromBackup(data);
      if (quietWindows.isNotEmpty) {
        await QuietWindowService.instance.save(quietWindows);
      }

      return (
        ok: true,
        message:
            'تم استرجاع $entryCount ساعة و$goalCount أهداف و${categories.length} تصنيف و${quietWindows.length} وقت صمت بنجاح ✓',
        settings: restoredSettings,
      );
    } catch (e, st) {
      logError('restoreBackup', e, st);
      return (ok: false, message: 'تعذر قراءة النسخة الاحتياطية — تأكد من لصق كود JSON كامل', settings: null);
    }
  }
}
