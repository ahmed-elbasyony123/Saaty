import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';

JournalEntry _entry({
  String id = 'e1',
  String text = 'عمل',
  int updatedAt = 100,
  int? deletedAt,
}) =>
    JournalEntry(
      id: id,
      date: '2026-01-01',
      hour: 9,
      text: text,
      category: 'عمل',
      mood: '🔥',
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );

void main() {
  group('sync conflict rules', () {
    test('local wins when the server copy is missing or older', () {
      expect(CloudSyncService.localIsNewer(100, null), isTrue);
      expect(CloudSyncService.localIsNewer(101, 100), isTrue);
      expect(CloudSyncService.localIsNewer(100, 100), isFalse);
      expect(CloudSyncService.localIsNewer(99, 100), isFalse);
    });

    test('remote wins when the local copy is missing or older', () {
      expect(CloudSyncService.remoteIsNewer(100, null), isTrue);
      expect(CloudSyncService.remoteIsNewer(101, 100), isTrue);
      expect(CloudSyncService.remoteIsNewer(100, 100), isFalse);
      expect(CloudSyncService.remoteIsNewer(99, 100), isFalse);
    });
  });

  group('goal rows keep subtask priorities', () {
    test('a prioritised milestone survives push and pull', () {
      final goal = Goal(
        id: 'g1',
        title: 'إطلاق التطبيق',
        category: 'عمل',
        targetHours: 10,
        milestones: [
          GoalMilestone(id: 'm1', goalId: 'g1', text: 'أ', priority: 1),
          GoalMilestone(id: 'm2', goalId: 'g1', text: 'ب'),
        ],
      );

      // The push writes the milestone's own db map into the goal's jsonb, so
      // the key travels with the row and needs no server migration.
      final pushed = goal.toCloudJson(userId: 'user-1');
      final milestones = (pushed['milestones'] as List).cast<Map>();
      expect(milestones.first['priority'], 1);
      expect(milestones.last.containsKey('priority'), isTrue);
      expect(milestones.last['priority'], isNull);

      // The pull reads them back through GoalMilestone.fromDbMap.
      final pulled = CloudSyncService.goalFromRemote(pushed);
      expect(pulled.milestones.map((m) => m.priority), [1, null]);
    });
  });

  group('goal rows keep a quick-added schedule', () {
    test('date, time and rule survive push and pull', () {
      final rule = RecurrenceRule.everyNDays(14);
      final goal = Goal(
        id: 'g1',
        title: 'إطلاق التطبيق',
        category: 'عمل',
        targetHours: 10,
        milestones: [
          GoalMilestone(
            id: 'm1',
            goalId: 'g1',
            text: 'مراجعة الفصل',
            dueDate: '2026-12-26',
            dueTime: '17:00',
            recurrence: rule,
          ),
        ],
      );

      final pushed = goal.toCloudJson(userId: 'user-1');
      final pushedMs = (pushed['milestones'] as List).cast<Map>();
      expect(pushedMs.first['due_date'], '2026-12-26');
      expect(pushedMs.first['due_time'], '17:00');
      expect(pushedMs.first['recurrence_rule'], isNotNull);

      final pulled = CloudSyncService.goalFromRemote(pushed);
      final milestone = pulled.milestones.single;
      expect(milestone.dueDate, '2026-12-26');
      expect(milestone.dueTime, '17:00');
      expect(milestone.recurrence, rule);
    });
  });

  group('entryToRemote / entryFromRemote', () {
    test('round trip without encryption', () {
      final settings = AppSettings(syncUserId: 'user-1');
      final row = CloudSyncService.entryToRemote(_entry(text: 'عمل'), settings);
      expect(row['user_id'], 'user-1');
      expect(row['deleted_at'], isNull);

      final back = CloudSyncService.entryFromRemote(row, settings);
      expect(back.id, 'e1');
      expect(back.text, 'عمل');
      expect(back.updatedAt, 100);
      expect(back.isDeleted, isFalse);
    });

    test('E2EE encrypts on upload and decrypts on download', () {
      final settings = AppSettings(e2eeEnabled: true, e2eePassphrase: 'pass');
      final row = CloudSyncService.entryToRemote(_entry(text: 'سري'), settings);
      expect(row['text'], isNot('سري'));
      expect((row['text'] as String).startsWith('ENC3::'), isTrue);
      expect(CloudSyncService.entryFromRemote(row, settings).text, 'سري');
    });

    test('a deleted entry uploads as a tombstone with no text', () {
      final settings = AppSettings();
      final row = CloudSyncService.entryToRemote(
        _entry(text: 'سري جداً', updatedAt: 200, deletedAt: 200),
        settings,
      );
      expect(row['text'], '');
      expect(row['deleted_at'], 200);

      final back = CloudSyncService.entryFromRemote(row, settings);
      expect(back.isDeleted, isTrue);
      expect(back.text, '');
    });
  });

  group('countdown push and pull (#101)', () {
    Countdown local({
      String id = 'c1',
      String title = 'امتحان',
      int updatedAt = 100,
      int? deletedAt,
    }) =>
        Countdown(
          id: id,
          title: title,
          date: '2027-01-14',
          updatedAt: updatedAt,
          deletedAt: deletedAt,
        );

    Map<String, dynamic> remote({
      String id = 'c1',
      String title = 'امتحان',
      int updatedAt = 100,
      int? deletedAt,
    }) =>
        {
          'id': id,
          'title': title,
          'date': '2027-01-14',
          'emoji': null,
          'position': 0,
          'updated_at': updatedAt,
          'deleted_at': deletedAt,
        };

    test('a local countdown uploads with the user id and its fields', () {
      final row = CloudSyncService.countdownToRemote(
        local(),
        AppSettings(syncUserId: 'user-1'),
      );
      expect(row['user_id'], 'user-1');
      expect(row['title'], 'امتحان');
      expect(row['date'], '2027-01-14');
      expect(row['updated_at'], 100);
      expect(row['deleted_at'], isNull);
    });

    test('a tombstone uploads with no title', () {
      final row = CloudSyncService.countdownToRemote(
        local(updatedAt: 200, deletedAt: 200),
        AppSettings(),
      );
      expect(row['title'], '');
      expect(row['deleted_at'], 200);
    });

    test('push: a newer local row wins, an older one does not', () {
      expect(CloudSyncService.localIsNewer(300, 200), isTrue);
      expect(CloudSyncService.localIsNewer(100, 200), isFalse);
      expect(CloudSyncService.localIsNewer(100, null), isTrue);
    });

    test('pull: last write wins on an edited title', () {
      final editedOnPhone = [local(title: 'نسخة الموبايل', updatedAt: 300)];
      final olderRemote = [remote(title: 'نسخة الكمبيوتر', updatedAt: 200)];
      expect(
        CloudSyncService.planCountdownPull(
          remoteRows: olderRemote,
          localCountdowns: editedOnPhone,
        ),
        isEmpty,
      );

      final newerRemote = [remote(title: 'نسخة الكمبيوتر', updatedAt: 400)];
      final pulled = CloudSyncService.planCountdownPull(
        remoteRows: newerRemote,
        localCountdowns: editedOnPhone,
      );
      expect(pulled, hasLength(1));
      expect(pulled.single.title, 'نسخة الكمبيوتر');
      expect(pulled.single.updatedAt, 400);
    });

    test('pull: a remote tombstone removes the local row', () {
      final pulled = CloudSyncService.planCountdownPull(
        remoteRows: [remote(updatedAt: 500, deletedAt: 500)],
        localCountdowns: [local(updatedAt: 100)],
      );
      expect(pulled, hasLength(1));
      expect(pulled.single.isDeleted, isTrue);
      expect(pulled.single.deletedAt, 500);
      expect(sortCountdownsForDisplay(pulled), isEmpty);
    });

    test('pull: a row this device does not have is written', () {
      final pulled = CloudSyncService.planCountdownPull(
        remoteRows: [remote(id: 'c9', title: 'سفر')],
        localCountdowns: const [],
      );
      expect(pulled.single.id, 'c9');
      expect(pulled.single.title, 'سفر');
    });
  });

  group('habit rows merge like every other stamped row (#103)', () {
    Habit local({
      String id = 'h1',
      String name = 'رياضة',
      int updatedAt = 100,
      int? deletedAt,
      int? archivedAt,
    }) =>
        Habit(
          id: id,
          name: name,
          emoji: '🏃',
          targetPerWeek: 3,
          updatedAt: updatedAt,
          deletedAt: deletedAt,
          archivedAt: archivedAt,
        );

    Map<String, dynamic> remote({
      String id = 'h1',
      String name = 'رياضة',
      int updatedAt = 200,
      int? deletedAt,
      int? archivedAt,
    }) =>
        Habit(
          id: id,
          name: name,
          emoji: '🏃',
          targetPerWeek: 3,
          updatedAt: updatedAt,
          deletedAt: deletedAt,
          archivedAt: archivedAt,
        ).toDbMap();

    test('a newer server habit replaces the local copy', () {
      final pulled = CloudSyncService.planHabitPull(
        remoteRows: [remote(name: 'نسخة الكمبيوتر', updatedAt: 400)],
        localHabits: [local(updatedAt: 300)],
      );

      expect(pulled, hasLength(1));
      expect(pulled.single.name, 'نسخة الكمبيوتر');
      expect(pulled.single.updatedAt, 400);
      expect(pulled.single.targetPerWeek, 3);
    });

    test('an older server habit does not overwrite the local edit', () {
      expect(
        CloudSyncService.planHabitPull(
          remoteRows: [remote(updatedAt: 200)],
          localHabits: [local(name: 'نسخة الموبايل', updatedAt: 300)],
        ),
        isEmpty,
      );
    });

    test('a remote tombstone removes the habit', () {
      final pulled = CloudSyncService.planHabitPull(
        remoteRows: [remote(updatedAt: 500, deletedAt: 500)],
        localHabits: [local(updatedAt: 100)],
      );

      expect(pulled.single.isDeleted, isTrue);
    });

    test('an archived habit travels as an archived row, not a delete', () {
      final pulled = CloudSyncService.planHabitPull(
        remoteRows: [remote(updatedAt: 500, archivedAt: 450)],
        localHabits: [local(updatedAt: 100)],
      );

      expect(pulled.single.isArchived, isTrue);
      expect(pulled.single.isDeleted, isFalse);
    });

    test('a tombstone pushes with no name, the way a deleted entry does', () {
      final row = CloudSyncService.habitToRemote(
        local(name: 'رياضة', deletedAt: 900),
        AppSettings(syncUserId: 'user_1'),
      );

      expect(row['name'], '');
      expect(row['user_id'], 'user_1');
      expect(row['deleted_at'], 900);
    });

    test('check-ins pull by the same last-write-wins rule', () {
      final remoteNewer = [
        HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25', updatedAt: 400)
            .toDbMap(),
      ];
      final pulled = CloudSyncService.planHabitCheckinPull(
        remoteRows: remoteNewer,
        localCheckins: const [],
      );
      expect(pulled.single.id, 'h1_2026-12-25');
      expect(pulled.single.date, '2026-12-25');

      expect(
        CloudSyncService.planHabitCheckinPull(
          remoteRows: [
            HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25', updatedAt: 100)
                .toDbMap(),
          ],
          localCheckins: [
            HabitCheckin.forDay(
              habitId: 'h1',
              date: '2026-12-25',
              updatedAt: 300,
            ),
          ],
        ),
        isEmpty,
      );
    });

    test('a remote un-tick removes the local tick', () {
      final pulled = CloudSyncService.planHabitCheckinPull(
        remoteRows: [
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25', updatedAt: 500)
              .copyWith(deletedAt: 500)
              .toDbMap(),
        ],
        localCheckins: [
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25', updatedAt: 100),
        ],
      );

      expect(pulled.single.isDeleted, isTrue);
    });

    test('a check-in pushes with the syncing user on it', () {
      final row = CloudSyncService.habitCheckinToRemote(
        HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25'),
        AppSettings(syncUserId: 'user_1'),
      );

      expect(row['user_id'], 'user_1');
      expect(row['habit_id'], 'h1');
      expect(row['date'], '2026-12-25');
    });
  });
}
