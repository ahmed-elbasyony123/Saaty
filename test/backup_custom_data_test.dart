import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/backup_service.dart';
import 'package:saaty_journal/services/quiet_window_service.dart';
import 'package:saaty_journal/services/taxonomy_service.dart';

void main() {
  test('backup payload includes categories, tags, and quiet windows', () {
    final payload = BackupService.buildBackupPayload(
      settings: AppSettings(displayName: 'أحمد', e2eePassphrase: 'secret'),
      entries: const [],
      goals: const [],
      health: const [],
      categories: const [
        CategoryDef(name: 'رياضة', emoji: '🏃', colorValue: 0xFF16A34A),
      ],
      tags: const [TagDef(label: 'جري', category: 'رياضة')],
      quietWindows: const [
        QuietWindow(
          id: 'w1',
          name: 'النوم',
          startMinute: 23 * 60,
          endMinute: 7 * 60,
        ),
      ],
      exportedAt: DateTime(2026, 1, 1),
    );

    final json = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
    expect((json['categories'] as List).length, 1);
    expect((json['tags'] as List).length, 1);
    expect((json['quiet_windows'] as List).length, 1);
    // Secrets stay out of the backup.
    expect(payload.containsKey('e2eePassphrase'), isFalse);
    final settings = payload['settings'] as Map<String, dynamic>;
    expect(settings.containsKey('e2eePassphrase'), isFalse);
    expect(settings.containsKey('pinHash'), isFalse);

    final categories = BackupService.categoriesFromBackup(json);
    expect(categories.first.name, 'رياضة');
    final tags = BackupService.tagsFromBackup(json);
    expect(tags.first.label, 'جري');
    final windows = BackupService.quietWindowsFromBackup(json);
    expect(windows.first.startHour, 23);
    expect(windows.first.endHour, 7);
  });

  test('old backup without custom data gives empty lists', () {
    final json = <String, dynamic>{'app': 'saaty'};
    expect(BackupService.categoriesFromBackup(json), isEmpty);
    expect(BackupService.tagsFromBackup(json), isEmpty);
    expect(BackupService.quietWindowsFromBackup(json), isEmpty);
  });
}
