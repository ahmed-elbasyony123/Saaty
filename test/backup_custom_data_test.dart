import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/backup_service.dart';
import 'package:saaty_journal/services/quiet_window_service.dart';
import 'package:saaty_journal/services/taxonomy_service.dart';

void main() {
  test('backup payload includes categories, tags, and quiet windows', () {
    final payload = BackupService.buildBackupPayload(
      settings: AppSettings(
        displayName: 'أحمد',
        e2eePassphrase: 'secret',
        pinHash: 'pbkdf2-hash',
        notionToken: 'ntn_secret',
        syncUserId: 'user_123',
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'anon_secret',
        spentXp: 120,
        ownedShopItems: const ['theme:indigo', 'acc:crown'],
        hardModeDefault: true,
        flipToFocusEnabled: true,
        soundsEnabled: true,
      ),
      entries: [
        JournalEntry(
          id: 'e1',
          date: '2026-12-18',
          hour: 10,
          text: 'مراجعة Flutter',
          category: 'دراسة',
          mood: '🔥',
          goalId: 'g1',
        ),
      ],
      goals: [
        Goal(
          id: 'g1',
          title: 'إطلاق تطبيق ساعتي',
          category: 'عمل',
          targetHours: 20,
          loggedHours: 2,
          loggedMinutes: 145,
          deadline: null,
          milestones: [
            GoalMilestone(
              id: 'm1',
              goalId: 'g1',
              text: 'اختبار النسخ الاحتياطي',
              done: true,
              spentMinutes: 50,
              priority: 2,
            ),
          ],
        ),
      ],
      health: [
        HealthLog(
          date: '2026-12-18',
          sleepHours: 7.5,
          steps: 8500,
          activityMinutes: 45,
        ),
      ],
      pomodoroSessions: [
        PomodoroSession(
          id: 'p_live',
          date: '2026-12-18',
          startedAt: 1766052000000,
          durationMinutes: 25,
          goalId: 'g1',
          milestoneId: 'm1',
          taskText: 'اختبار',
          isManual: false,
          xpEarned: 35,
          hardMode: true,
        ),
        PomodoroSession(
          id: 'p_manual',
          date: '2026-12-18',
          startedAt: 1766055600000,
          durationMinutes: 40,
          goalId: 'g1',
          taskText: 'مذاكرة خارجية',
          isManual: true,
          xpEarned: 0,
          hardMode: false,
        ),
      ],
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
      habits: [
        Habit(
          id: 'h1',
          name: 'رياضة',
          emoji: '🏃',
          targetPerWeek: 3,
          updatedAt: 700,
        ),
      ],
      habitCheckins: [
        HabitCheckin.forDay(
          habitId: 'h1',
          date: '2026-12-18',
          updatedAt: 701,
        ),
      ],
      exportedAt: DateTime(2026, 12, 18),
    );

    final json = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
    expect(json['app'], 'saaty');
    expect((json['categories'] as List).length, 1);
    expect((json['tags'] as List).length, 1);
    expect((json['quiet_windows'] as List).length, 1);
    expect((json['entries'] as List).length, 1);
    expect((json['goals'] as List).length, 1);
    expect((json['health_logs'] as List).length, 1);
    expect((json['pomodoro_sessions'] as List).length, 2);

    // All sensitive secrets must stay out of the exported backup.
    final settingsMap = json['settings'] as Map<String, dynamic>;
    for (final secretKey in const [
      'e2eePassphrase',
      'pinHash',
      'notionToken',
      'syncUserId',
      'supabaseUrl',
      'supabaseAnonKey',
    ]) {
      expect(settingsMap.containsKey(secretKey), isFalse,
          reason: '$secretKey must be excluded from backups');
    }

    // Round-trip deserialization of settings, entries, goals, health, pomodoros
    final restoredSettings = AppSettings.fromJson(settingsMap);
    expect(restoredSettings.displayName, 'أحمد');
    expect(restoredSettings.spentXp, 120);
    expect(restoredSettings.ownedShopItems, containsAll(['theme:indigo', 'acc:crown']));
    expect(restoredSettings.hardModeDefault, isTrue);

    final restoredEntry = JournalEntry.fromDbMap(
      (json['entries'] as List).first as Map<String, dynamic>,
    );
    expect(restoredEntry.id, 'e1');
    expect(restoredEntry.text, 'مراجعة Flutter');
    expect(restoredEntry.goalId, 'g1');

    final rawGoal = (json['goals'] as List).first as Map<String, dynamic>;
    final restoredMs = (rawGoal['milestones'] as List)
        .map((m) => GoalMilestone.fromDbMap(m as Map<String, dynamic>))
        .toList();
    final restoredGoal = Goal.fromDbMap(rawGoal, milestones: restoredMs);
    expect(restoredGoal.loggedMinutes, 145);
    expect(restoredGoal.deadline, isNull);
    expect(restoredGoal.milestones.first.spentMinutes, 50);
    // A prioritised subtask keeps its rank through backup and restore.
    expect(restoredGoal.milestones.first.priority, 2);

    final restoredHealth = HealthLog.fromDbMap(
      (json['health_logs'] as List).first as Map<String, dynamic>,
    );
    expect(restoredHealth.sleepHours, 7.5);
    expect(restoredHealth.steps, 8500);

    // Habits and their check-ins survive backup and restore (#103).
    final restoredHabit = Habit.fromDbMap(
      (json['habits'] as List).first as Map<String, dynamic>,
    );
    expect(restoredHabit.name, 'رياضة');
    expect(restoredHabit.emoji, '🏃');
    expect(restoredHabit.targetPerWeek, 3);
    expect(restoredHabit.updatedAt, 700);

    final restoredCheckin = HabitCheckin.fromDbMap(
      (json['habit_checkins'] as List).first as Map<String, dynamic>,
    );
    expect(restoredCheckin.id, 'h1_2026-12-18');
    expect(restoredCheckin.habitId, 'h1');
    expect(restoredCheckin.date, '2026-12-18');

    final restoredPomos = (json['pomodoro_sessions'] as List)
        .map((p) => PomodoroSession.fromDbMap(p as Map<String, dynamic>))
        .toList();
    expect(restoredPomos[0].hardMode, isTrue);
    expect(restoredPomos[0].xpEarned, 35);
    expect(restoredPomos[1].isManual, isTrue);
    expect(restoredPomos[1].xpEarned, 0);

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

  test('countdowns travel in the payload and restore with none when absent',
      () {
    final payload = BackupService.buildBackupPayload(
      settings: AppSettings(),
      entries: const [],
      goals: const [],
      health: const [],
      categories: const [],
      tags: const [],
      quietWindows: const [],
      countdowns: [
        Countdown(
          id: 'c1',
          title: 'امتحان',
          date: '2027-01-14',
          emoji: '📚',
          updatedAt: 900,
        ),
        Countdown(id: 'c2', title: 'سفر', date: '2027-03-01', updatedAt: 901),
      ],
      exportedAt: DateTime(2026, 12, 25),
    );
    final json = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
    // The payload version moves with the schema: v17 added the telemetry
    // columns, so a restore on an older build is visible as a version
    // mismatch rather than a silent drop (#92).
    expect(json['version'], '17.0');
    final rows = (json['countdowns'] as List)
        .map((c) => Countdown.fromDbMap(c as Map<String, dynamic>))
        .toList();
    expect(rows, hasLength(2));
    expect(rows[0].title, 'امتحان');
    expect(rows[0].emoji, '📚');
    expect(rows[1].emoji, isNull);
    expect(rows[1].updatedAt, 901);

    // A backup written before the countdown existed has no key at all, and
    // restoring it leaves the device with none rather than failing.
    final old = BackupService.buildBackupPayload(
      settings: AppSettings(),
      entries: const [],
      goals: const [],
      health: const [],
      categories: const [],
      tags: const [],
      quietWindows: const [],
    );
    expect(old['countdowns'], isEmpty);
  });

  test('a backup written before habits restores with none', () {
    final payload = BackupService.buildBackupPayload(
      settings: AppSettings(),
      entries: const [],
      goals: const [],
      health: const [],
      categories: const [],
      tags: const [],
      quietWindows: const [],
    );

    // The keys exist and are empty, so a restore loop over them writes nothing
    // instead of failing on a missing key.
    expect(payload['habits'], isEmpty);
    expect(payload['habit_checkins'], isEmpty);
  });
}
