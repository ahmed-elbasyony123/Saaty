import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/backup_service.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';

/// A subtask's repeat rule and completion date across the three places a
/// subtask is written (#102): the SQLite row, the goal's cloud jsonb, and the
/// backup payload. All three go through `GoalMilestone.toDbMap` /
/// `GoalMilestone.fromDbMap`, so this is really one reader under test — with
/// the rule that an absent rule must never come back as daily.
void main() {
  GoalMilestone subtask({RecurrenceRule? rule, String? completedAt}) =>
      GoalMilestone(
        id: 'm1',
        goalId: 'g1',
        text: 'مراجعة أسبوعية',
        spentMinutes: 45,
        priority: 1,
        recurrence: rule,
        completedAt: completedAt,
      );

  Goal goalWith(GoalMilestone m) => Goal(
        id: 'g1',
        title: 'صيانة',
        category: 'عمل',
        targetHours: 10,
        loggedMinutes: 45,
        milestones: [m],
      );

  group('the row', () {
    test('carries a rule and a completion', () {
      final back = GoalMilestone.fromDbMap(
        subtask(rule: RecurrenceRule.monthly(31), completedAt: '2026-12-31')
            .toDbMap(),
      );
      expect(back.recurrence, RecurrenceRule.monthly(31));
      expect(back.completedAt, '2026-12-31');
      expect(back.spentMinutes, 45);
      expect(back.priority, 1);
    });

    test('keeps both absent when there is nothing to carry', () {
      final map = subtask().toDbMap();
      expect(map['recurrence_rule'], isNull,
          reason: 'written even when null, so a cleared rule clears the row');
      expect(map['completed_at'], isNull);

      final back = GoalMilestone.fromDbMap(map);
      expect(back.recurrence, isNull);
      expect(back.completedAt, isNull);
    });

    test('a cloud row that carries the rule as a map reads the same way', () {
      // jsonb round trips the decoded map, not the TEXT the phone wrote.
      final back = GoalMilestone.fromDbMap({
        'id': 'm1',
        'goal_id': 'g1',
        'text': 'x',
        'done': 0,
        'recurrence_rule': RecurrenceRule.daily.toJson(),
        'completed_at': '2026-12-25',
      });
      expect(back.recurrence, RecurrenceRule.daily);
      expect(back.completedAt, '2026-12-25');
    });
  });

  group('the cloud goal', () {
    test('round trips the rule inside the goal jsonb', () {
      final remote = goalWith(
        subtask(rule: RecurrenceRule.weekly([1, 4]), completedAt: '2026-12-25'),
      ).toCloudJson();
      final back = CloudSyncService.goalFromRemote(remote);
      final m = back.milestones.single;
      expect(m.recurrence, RecurrenceRule.weekly([1, 4]));
      expect(m.completedAt, '2026-12-25');
    });
  });

  group('the backup payload', () {
    test('round trips the rule through export and restore', () {
      final payload = BackupService.buildBackupPayload(
        settings: AppSettings(),
        entries: const [],
        goals: [
          goalWith(
            subtask(
              rule: RecurrenceRule.everyNDays(3),
              completedAt: '2026-12-24',
            ),
          ),
        ],
        health: const [],
        categories: const [],
        tags: const [],
        quietWindows: const [],
        exportedAt: DateTime(2026, 12, 25),
      );

      final goalRow =
          (payload['goals'] as List).single as Map<String, dynamic>;
      final milestoneRow =
          (goalRow['milestones'] as List).single as Map<String, dynamic>;
      final back = GoalMilestone.fromDbMap(milestoneRow);
      expect(back.recurrence, RecurrenceRule.everyNDays(3));
      expect(back.completedAt, '2026-12-24');
    });

    test('a subtask with no rule restores with no rule', () {
      final payload = BackupService.buildBackupPayload(
        settings: AppSettings(),
        entries: const [],
        goals: [goalWith(subtask())],
        health: const [],
        categories: const [],
        tags: const [],
        quietWindows: const [],
        exportedAt: DateTime(2026, 12, 25),
      );
      final goalRow =
          (payload['goals'] as List).single as Map<String, dynamic>;
      final milestoneRow =
          (goalRow['milestones'] as List).single as Map<String, dynamic>;
      expect(GoalMilestone.fromDbMap(milestoneRow).recurrence, isNull);
    });
  });
}
