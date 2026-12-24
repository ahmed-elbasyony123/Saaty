import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/app_data_store.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';

JournalEntry _entry({
  String id = 'e1',
  String date = '2026-01-01',
  int hour = 9,
  String text = 'عمل',
  int updatedAt = 100,
  int? deletedAt,
}) =>
    JournalEntry(
      id: id,
      date: date,
      hour: hour,
      text: text,
      category: 'عمل',
      mood: '🔥',
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );

PomodoroSession _session({
  String id = 'p_100_aa',
  String date = '2026-01-01',
  int startedAt = 100,
  int durationMinutes = 25,
  String? goalId = 'g1',
  String taskText = 'قراءة',
  List<PomodoroSegment> segments = const [],
  int? updatedAt,
  int? deletedAt,
}) =>
    PomodoroSession(
      id: id,
      date: date,
      startedAt: startedAt,
      durationMinutes: durationMinutes,
      goalId: goalId,
      taskText: taskText,
      segments: segments,
      updatedAt: updatedAt ?? startedAt,
      deletedAt: deletedAt,
    );

void main() {
  _pomodoroIdTests();

  group('deterministic tie-breaking', () {
    test('a newer stamp wins regardless of id', () {
      expect(
        CloudSyncService.shouldApplyRemote(
          remoteUpdatedAt: 200,
          localUpdatedAt: 100,
          localId: 'z',
          remoteId: 'a',
        ),
        isTrue,
      );
      expect(
        CloudSyncService.shouldApplyRemote(
          remoteUpdatedAt: 100,
          localUpdatedAt: 200,
          localId: 'a',
          remoteId: 'z',
        ),
        isFalse,
      );
    });

    test('an equal stamp is settled by the greater id', () {
      expect(
        CloudSyncService.shouldApplyRemote(
          remoteUpdatedAt: 100,
          localUpdatedAt: 100,
          localId: 'e_aaa',
          remoteId: 'e_bbb',
        ),
        isTrue,
      );
      expect(
        CloudSyncService.shouldApplyRemote(
          remoteUpdatedAt: 100,
          localUpdatedAt: 100,
          localId: 'e_bbb',
          remoteId: 'e_aaa',
        ),
        isFalse,
      );
      // Both devices compute the same answer, so they converge on one row.
      expect(
        CloudSyncService.remoteWinsTie('e_aaa', 'e_bbb'),
        isNot(CloudSyncService.remoteWinsTie('e_bbb', 'e_aaa')),
      );
    });

    test('a row this device has never seen is applied', () {
      expect(
        CloudSyncService.shouldApplyRemote(
          remoteUpdatedAt: 0,
          localUpdatedAt: null,
          localId: 'e1',
          remoteId: 'e1',
        ),
        isTrue,
      );
    });
  });

  group('(date, hour) collisions', () {
    test('the losing local entry becomes an empty tombstone', () {
      final resolved = CloudSyncService.resolveJournalCollision(
        incoming: _entry(id: 'e_remote', text: 'من الجهاز الآخر', updatedAt: 200),
        existing: _entry(id: 'e_local', text: 'نصي', updatedAt: 100),
        now: 900,
      );

      expect(resolved.winner!.id, 'e_remote');
      expect(resolved.winner!.text, 'من الجهاز الآخر');
      expect(resolved.tombstone, isNotNull);
      expect(resolved.tombstone!.id, 'e_local');
      expect(resolved.tombstone!.text, isEmpty);
      expect(resolved.tombstone!.deletedAt, 900);
      // The tombstone carries a newer stamp so it travels to the other device.
      expect(resolved.tombstone!.updatedAt, 900);
    });

    test('a local entry that wins keeps the slot and nothing is written', () {
      final resolved = CloudSyncService.resolveJournalCollision(
        incoming: _entry(id: 'e_remote', updatedAt: 100),
        existing: _entry(id: 'e_local', text: 'نصي', updatedAt: 200),
        now: 900,
      );

      expect(resolved.winner, isNull);
      expect(resolved.tombstone, isNull);
    });

    test('an equal stamp on a taken slot still resolves one way', () {
      final resolved = CloudSyncService.resolveJournalCollision(
        incoming: _entry(id: 'e_bbb', updatedAt: 100),
        existing: _entry(id: 'e_aaa', updatedAt: 100),
        now: 900,
      );

      expect(resolved.winner!.id, 'e_bbb');
      expect(resolved.tombstone!.id, 'e_aaa');
    });

    test('the same entry never tombstones itself', () {
      final resolved = CloudSyncService.resolveJournalCollision(
        incoming: _entry(id: 'e1', updatedAt: 200),
        existing: _entry(id: 'e1', updatedAt: 100),
        now: 900,
      );

      expect(resolved.winner!.id, 'e1');
      expect(resolved.tombstone, isNull);
    });
  });

  group('Pomodoro sessions', () {
    test('a pulled session writes the row and never credits goal minutes', () async {
      final data = InMemoryAppDataStore();
      await data.upsertGoal(
        Goal(
          id: 'g1',
          title: 'هدف',
          category: 'عمل',
          targetHours: 10,
          loggedMinutes: 50,
          updatedAt: 100,
        ),
      );

      final plan = CloudSyncService.planPomodoroPull(
        remoteRows: [
          CloudSyncService.pomodoroToRemote(_session(), AppSettings()),
        ],
        localSessions: const [],
        settings: AppSettings(),
      );
      expect(plan.toWrite, hasLength(1));
      expect(plan.needsPassphrase, isFalse);

      await CloudSyncService.applyPomodoroPull(data, plan.toWrite);

      expect((await data.getAllPomodoroSessions()).single.id, 'p_100_aa');
      // The minutes already travelled on the goal row; pulling the session
      // must not add them a second time.
      expect((await data.getAllGoals()).single.loggedMinutes, 50);
    });

    test('a round trip keeps the session, its split and its tombstone', () {
      final settings = AppSettings(e2eeEnabled: true, e2eePassphrase: 'كلمة');
      final session = _session(
        segments: [
          PomodoroSegment(goalId: 'g1', milestoneId: 'm1', minutes: 15),
          PomodoroSegment(goalId: 'g1', milestoneId: 'm2', minutes: 10),
        ],
      );
      final row = CloudSyncService.pomodoroToRemote(session, settings);
      expect((row['task_text'] as String).startsWith('ENC3::'), isTrue);

      final back = CloudSyncService.pomodoroFromRemote(row, settings);
      expect(back.needsPassphrase, isFalse);
      expect(back.session!.taskText, 'قراءة');
      expect(back.session!.segments, hasLength(2));
      expect(back.session!.segments.first.minutes, 15);

      final tombstone = CloudSyncService.pomodoroToRemote(
        _session(deletedAt: 500, updatedAt: 500),
        settings,
      );
      expect(tombstone['task_text'], isEmpty);
      expect(tombstone['deleted_at'], 500);
      expect(
        CloudSyncService.pomodoroFromRemote(tombstone, settings).session!.isDeleted,
        isTrue,
      );
    });

    test('ciphertext this device cannot open is refused, not written', () {
      final encrypted = CloudSyncService.pomodoroToRemote(
        _session(),
        AppSettings(e2eeEnabled: true, e2eePassphrase: 'كلمة'),
      );

      final plan = CloudSyncService.planPomodoroPull(
        remoteRows: [encrypted],
        localSessions: const [],
        settings: AppSettings(),
      );

      expect(plan.toWrite, isEmpty);
      expect(plan.needsPassphrase, isTrue);
    });

    test('a session the device already has newer is left alone', () {
      final plan = CloudSyncService.planPomodoroPull(
        remoteRows: [
          CloudSyncService.pomodoroToRemote(
            _session(updatedAt: 100),
            AppSettings(),
          ),
        ],
        localSessions: [_session(updatedAt: 200)],
        settings: AppSettings(),
      );

      expect(plan.toWrite, isEmpty);
    });
  });
}

void _pomodoroIdTests() {
  group('Pomodoro session ids', () {
    test('the same millisecond still yields different ids', () {
      final a = PomodoroService.newSessionId(nowMs: 1700000000000);
      final b = PomodoroService.newSessionId(nowMs: 1700000000000);
      expect(a, isNot(b));
      expect(a.startsWith('p_1700000000000_'), isTrue);
      expect(b.startsWith('p_1700000000000_'), isTrue);
    });

    test('the id keeps the p_<ms>_<rand> shape', () {
      final id = PomodoroService.newSessionId(nowMs: 42, random: Random(7));
      expect(RegExp(r'^p_42_[0-9a-f]{5}$').hasMatch(id), isTrue);
    });
  });
}
