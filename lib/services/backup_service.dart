import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/app_models.dart';
import 'app_log.dart';
import 'database_service.dart';
import 'settings_service.dart';

class BackupService {
  static Future<String> exportAllToJson(AppSettings settings) async {
    final entries = await DatabaseService.instance.getAllEntries();
    final goals = await DatabaseService.instance.getAllGoals();
    final health = await DatabaseService.instance.getAllHealthLogs();

    // Never write secrets to the shared backup (PIN hash, encryption
    // passphrase, Notion token, account sync id).
    final safeSettings = Map<String, dynamic>.from(settings.toJson())
      ..remove('pinHash')
      ..remove('e2eePassphrase')
      ..remove('notionToken')
      ..remove('syncUserId');

    final payload = {
      'app': 'saaty',
      'version': '10.0',
      'exportedAt': DateTime.now().toIso8601String(),
      'secretsExcluded': true,
      'settings': safeSettings,
      'entries': entries.map((e) => e.toDbMap()).toList(),
      'goals': goals.map((g) => {
        ...g.toDbMap(),
        'milestones': g.milestones.map((m) => m.toDbMap()).toList(),
      }).toList(),
      'health_logs': health.map((h) => h.toDbMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Future<void> shareBackup(AppSettings settings) async {
    final jsonStr = await exportAllToJson(settings);
    await Clipboard.setData(ClipboardData(text: jsonStr));
    await Share.share(jsonStr, subject: 'نسخة احتياطية — تطبيق ساعتي');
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

      if (data['health_logs'] is List) {
        for (final item in (data['health_logs'] as List)) {
          if (item is Map<String, dynamic>) {
            await DatabaseService.instance.upsertHealthLog(HealthLog.fromDbMap(item));
          }
        }
      }

      return (
        ok: true,
        message: 'تم استرجاع $entryCount ساعة و$goalCount أهداف بنجاح ✓',
        settings: restoredSettings,
      );
    } catch (e, st) {
      logError('restoreBackup', e, st);
      return (ok: false, message: 'تعذر قراءة النسخة الاحتياطية — تأكد من لصق كود JSON كامل', settings: null);
    }
  }
}
