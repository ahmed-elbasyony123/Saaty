import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';

void main() {
  group('cloud sync paging', () {
    test('uses 500 rows per page', () {
      expect(CloudSyncService.pageSize, 500);
    });

    test('page offsets grow by page size', () {
      expect(CloudSyncService.pageOffset(0), 0);
      expect(CloudSyncService.pageOffset(1), 500);
      expect(CloudSyncService.pageOffset(3), 1500);
    });

    test('more pages are read only when the page is full', () {
      expect(CloudSyncService.hasMoreRows(500), isTrue);
      expect(CloudSyncService.hasMoreRows(501), isTrue);
      expect(CloudSyncService.hasMoreRows(499), isFalse);
      expect(CloudSyncService.hasMoreRows(0), isFalse);
    });
  });

  group('goal and health cloud rows', () {
    test('goal round trip keeps milestones and tombstones', () {
      final goal = Goal(
        id: 'g1',
        title: 'هدف',
        category: 'عمل',
        targetHours: 10,
        loggedHours: 3,
        milestones: [
          GoalMilestone(id: 'm1', goalId: 'g1', text: 'خطوة', done: true),
        ],
        updatedAt: 500,
      );
      final row = goal.toCloudJson(userId: 'u1');
      expect(row['user_id'], 'u1');
      expect(row['updated_at'], 500);

      final back = CloudSyncService.goalFromRemote(row);
      expect(back.id, 'g1');
      expect(back.loggedHours, 3);
      expect(back.milestones.length, 1);
      expect(back.milestones.first.done, isTrue);
      expect(back.isDeleted, isFalse);

      final deleted = CloudSyncService.goalFromRemote({
        ...row,
        'deleted_at': 900,
      });
      expect(deleted.isDeleted, isTrue);
    });

    test('health log round trip keeps updated_at', () {
      final log = HealthLog(
        date: '2026-01-01',
        sleepHours: 7.5,
        steps: 8000,
        activityMinutes: 45,
        updatedAt: 321,
      );
      final row = log.toCloudJson(userId: 'u1');
      expect(row['user_id'], 'u1');
      final back = CloudSyncService.healthFromRemote(row);
      expect(back.sleepHours, 7.5);
      expect(back.steps, 8000);
      expect(back.updatedAt, 321);
    });
  });
}
