import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/sign_out_policy.dart';

/// #35: sign-out isolation.
JournalEntry _entry(String id, {required int updatedAt, int? deletedAt}) =>
    JournalEntry(
      id: id,
      date: '2026-12-24',
      hour: 9,
      text: 'سجل',
      category: 'عمل',
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );

PomodoroSession _session(String id, {required int updatedAt}) =>
    PomodoroSession(
      id: id,
      date: '2026-12-24',
      startedAt: updatedAt,
      durationMinutes: 25,
      updatedAt: updatedAt,
    );

Goal _goal(String id, {required int updatedAt}) => Goal(
      id: id,
      title: 'هدف',
      category: 'عمل',
      targetHours: 10,
      updatedAt: updatedAt,
    );

void main() {
  group('the sign-out plan', () {
    test('counts the rows that never reached the cloud', () {
      final plan = SignOutPolicy.plan(
        entries: [
          _entry('old', updatedAt: 100),
          _entry('new', updatedAt: 900),
        ],
        sessions: [_session('s1', updatedAt: 800)],
        goals: [_goal('g1', updatedAt: 50)],
        lastCloudSyncAt: 500,
      );

      expect(plan.unsyncedEntries, 1);
      expect(plan.unsyncedSessions, 1);
      expect(plan.unsyncedGoals, 0);
      expect(plan.unsyncedTotal, 2);
      expect(plan.needsWarning, isTrue);
      expect(plan.warningMessage, contains('1 سجل'));
      expect(plan.warningMessage, contains('1 جلسة تركيز'));
    });

    test('nothing pending means no warning', () {
      final plan = SignOutPolicy.plan(
        entries: [_entry('old', updatedAt: 100)],
        sessions: const [],
        goals: const [],
        lastCloudSyncAt: 500,
      );

      expect(plan.needsWarning, isFalse);
      expect(plan.warningMessage, contains('متزامنة'));
    });

    test('a device that never synced counts every row', () {
      final plan = SignOutPolicy.plan(
        entries: [_entry('a', updatedAt: 1), _entry('b', updatedAt: 2)],
        sessions: const [],
        goals: const [],
        lastCloudSyncAt: 0,
      );

      expect(plan.unsyncedEntries, 2);
      expect(plan.needsWarning, isTrue);
    });

    test('tombstones are not work the user would lose', () {
      final plan = SignOutPolicy.plan(
        entries: [_entry('gone', updatedAt: 900, deletedAt: 950)],
        sessions: const [],
        goals: const [],
        lastCloudSyncAt: 500,
      );

      expect(plan.unsyncedTotal, 0);
      expect(plan.needsWarning, isFalse);
    });

    test('an empty device has nothing to warn about', () {
      final plan = SignOutPolicy.plan(
        entries: const [],
        sessions: const [],
        goals: const [],
        lastCloudSyncAt: 0,
      );

      expect(plan.needsWarning, isFalse);
      expect(plan.unsyncedTotal, 0);
    });
  });
}
