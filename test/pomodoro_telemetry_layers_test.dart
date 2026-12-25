import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/achievement_service.dart';
import 'package:saaty_journal/services/backup_service.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';
import 'package:saaty_journal/services/daily_quest_service.dart';
import 'package:saaty_journal/services/streak_service.dart';

/// The null-versus-zero rule, followed through every layer a row passes
/// (#92).
///
/// The schema can only say "nullable". What actually holds the rule is that no
/// layer puts a fallback in the way, and that is what these tests pin: a
/// measured zero survives as zero, and "not measured" survives as null, from
/// the model through sync and the backup, and through every reader that counts
/// rows as sessions.
void main() {
  PomodoroSession live({String id = 'p1', String date = '2026-12-25'}) =>
      PomodoroSession(
        id: id,
        date: date,
        startedAt: 1766653200000,
        durationMinutes: 25,
        plannedMinutes: 25,
        pauseCount: 0,
        totalPauseSec: 0,
        awayCount: 0,
        awaySec: 0,
        endedReason: PomodoroSession.reasonCompleted,
        localHour: 9,
        dayOfWeek: 5,
        telemetrySource: PomodoroSession.sourceLive,
        suggestedMinutes: null,
        longestFocusSec: 1500,
        timeToFirstPauseSec: null,
        sessionsTodayBefore: 0,
        focusMinutesTodayBefore: 0,
        utcOffsetMin: 120,
        telemetryVersion: PomodoroSession.telemetryVersionCurrent,
        unfocusedSec: 0,
        platform: 'android',
      );

  /// A row written before v17: no reason, no source, no signals.
  PomodoroSession legacy({String id = 'p_old', String date = '2026-12-20'}) =>
      PomodoroSession(
        id: id,
        date: date,
        startedAt: 1766200000000,
        durationMinutes: 25,
        taskText: 'قديمة',
      );

  void expectZeroSurvives(PomodoroSession row) {
    expect(row.pauseCount, 0);
    expect(row.totalPauseSec, 0);
    expect(row.awayCount, 0);
    expect(row.awaySec, 0);
    expect(row.sessionsTodayBefore, 0);
    expect(row.focusMinutesTodayBefore, 0);
    expect(row.unfocusedSec, 0);
    // No pause is not a pause at zero seconds.
    expect(row.timeToFirstPauseSec, isNull);
    // Nothing was proposed, so nothing is recorded.
    expect(row.suggestedMinutes, isNull);
  }

  void expectNullsSurvive(PomodoroSession row) {
    expect(row.pauseCount, isNull);
    expect(row.totalPauseSec, isNull);
    expect(row.awayCount, isNull);
    expect(row.awaySec, isNull);
    expect(row.endedReason, isNull);
    expect(row.localHour, isNull);
    expect(row.dayOfWeek, isNull);
    expect(row.energyRating, isNull);
    expect(row.telemetrySource, isNull);
    expect(row.suggestedMinutes, isNull);
    expect(row.longestFocusSec, isNull);
    expect(row.timeToFirstPauseSec, isNull);
    expect(row.sessionsTodayBefore, isNull);
    expect(row.focusMinutesTodayBefore, isNull);
    expect(row.utcOffsetMin, isNull);
    expect(row.telemetryVersion, isNull);
    expect(row.unfocusedSec, isNull);
    expect(row.platform, isNull);
  }

  group('the model', () {
    test('keeps a measured zero and a missing measurement apart', () {
      expectZeroSurvives(PomodoroSession.fromDbMap(live().toDbMap()));
      expectNullsSurvive(PomodoroSession.fromDbMap(legacy().toDbMap()));
    });

    test('toDbMap writes every telemetry key even when it is null', () {
      final map = legacy().toDbMap();
      for (final key in const [
        'pause_count',
        'total_pause_sec',
        'away_count',
        'away_sec',
        'ended_reason',
        'break_skipped',
        'local_hour',
        'day_of_week',
        'energy_rating',
        'telemetry_source',
        'suggested_minutes',
        'longest_focus_sec',
        'time_to_first_pause_sec',
        'sessions_today_before',
        'focus_minutes_today_before',
        'utc_offset_min',
        'telemetry_version',
        'unfocused_sec',
        'platform',
      ]) {
        expect(map.containsKey(key), isTrue, reason: '$key must be written');
        expect(map[key], isNull);
      }
    });

    test('countsAsSession is exactly completed, manual and legacy', () {
      bool counts(String? reason) => PomodoroSession(
        id: 'x',
        date: '2026-12-25',
        startedAt: 0,
        durationMinutes: 1,
        endedReason: reason,
      ).countsAsSession;

      expect(counts(null), isTrue, reason: 'a legacy row counts as today');
      expect(counts(PomodoroSession.reasonCompleted), isTrue);
      expect(counts(PomodoroSession.reasonManual), isTrue);
      expect(counts(PomodoroSession.reasonCancelled), isFalse);
      expect(counts(PomodoroSession.reasonAbandoned), isFalse);
    });
  });

  group('sync', () {
    test('a measured zero comes back as zero and a null as null', () {
      final settings = AppSettings(syncUserId: 'user-1');
      final pushed = CloudSyncService.pomodoroToRemote(live(), settings);
      final back = CloudSyncService.pomodoroFromRemote(pushed, settings).session!;
      expectZeroSurvives(back);

      final legacyPushed =
          CloudSyncService.pomodoroToRemote(legacy(), settings);
      final legacyBack =
          CloudSyncService.pomodoroFromRemote(legacyPushed, settings).session!;
      expectNullsSurvive(legacyBack);
    });

    test('a server row that predates the columns reads back null', () {
      final settings = AppSettings(syncUserId: 'user-1');
      final back = CloudSyncService.pomodoroFromRemote({
        'id': 'p_server_old',
        'date': '2026-12-01',
        'started_at': 1766000000000,
        'duration_minutes': 25,
        'task_text': '',
        'is_manual': false,
        'hard_mode': false,
      }, settings).session!;
      expectNullsSurvive(back);
    });
  });

  group('the backup', () {
    test('carries a measured zero through export and restore', () {
      final payload = BackupService.buildBackupPayload(
        settings: AppSettings(),
        entries: const [],
        goals: const [],
        health: const [],
        categories: const [],
        tags: const [],
        quietWindows: const [],
        pomodoroSessions: [live()],
      );
      final rows = (payload['pomodoro_sessions'] as List).cast<Map>();
      final back = PomodoroSession.fromDbMap(
        Map<String, dynamic>.from(rows.single),
      );
      expectZeroSurvives(back);
    });

    test('an old payload with no telemetry keys restores nulls', () {
      final back = PomodoroSession.fromDbMap({
        'id': 'p_old_payload',
        'date': '2026-11-01',
        'started_at': 1762000000000,
        'duration_minutes': 25,
        'task_text': '',
        'is_manual': 0,
        'xp_earned': 40,
        'hard_mode': 0,
      });
      expectNullsSurvive(back);
      expect(back.countsAsSession, isTrue);
    });
  });

  group('the readers', () {
    StreakSummary summaryFor(List<PomodoroSession> rows) =>
        StreakService.compute(
          entries: const [],
          goals: const [],
          totalPomodoros: 1,
          bonusXp: 0,
          pomodoroSessions: rows,
        );

    // One of each kind of row. The cancelled and abandoned ones are the point:
    // they exist in the table and must move nothing the user sees.
    final completed = live(id: 'p_done', date: '2026-12-25');
    final manual = PomodoroSession(
      id: 'p_manual',
      date: '2026-12-24',
      startedAt: 1766550000000,
      durationMinutes: 30,
      isManual: true,
      endedReason: PomodoroSession.reasonManual,
      telemetrySource: PomodoroSession.sourceManual,
    );
    final old = legacy(id: 'p_old', date: '2026-12-23');
    final cancelled = PomodoroSession(
      id: 'p_cancel',
      date: '2026-12-25',
      startedAt: 1766655000000,
      durationMinutes: 2,
      plannedMinutes: 25,
      isManual: true,
      endedReason: PomodoroSession.reasonCancelled,
      telemetrySource: PomodoroSession.sourceLive,
    );
    final abandoned = PomodoroSession(
      id: 'p_abandon',
      date: '2026-12-22',
      startedAt: 1766400000000,
      durationMinutes: 5,
      plannedMinutes: 25,
      isManual: true,
      endedReason: PomodoroSession.reasonAbandoned,
      telemetrySource: PomodoroSession.sourceLive,
    );

    final withCancelled = [completed, manual, old, cancelled, abandoned];
    final withoutCancelled = [completed, manual, old];

    test('the streak sees the same days either way', () {
      bool keeps(String dateKey, List<PomodoroSession> rows) =>
          StreakService.hasActivityOn(
            dateKey: dateKey,
            entries: const [],
            pomodoroSessions: rows,
          );

      // The completed day keeps the streak in both fixtures.
      expect(keeps('2026-12-25', withCancelled), isTrue);
      expect(keeps('2026-12-25', withoutCancelled), isTrue);
      // A day with only a cancelled or abandoned row does not.
      expect(keeps('2026-12-22', withCancelled), isFalse);
    });

    test('the achievement counts ignore cancelled and abandoned rows', () {
      final a = AchievementService.compute(
        summary: summaryFor(withoutCancelled),
        settings: AppSettings(),
        entries: const [],
        goals: const [],
        pomodoroSessions: withoutCancelled,
        claimedKeys: const {},
      );
      final b = AchievementService.compute(
        summary: summaryFor(withCancelled),
        settings: AppSettings(),
        entries: const [],
        goals: const [],
        pomodoroSessions: withCancelled,
        claimedKeys: const {},
      );
      expect(
        b.map((p) => p.currentValue).toList(),
        a.map((p) => p.currentValue).toList(),
      );
    });

    test('a cancelled session cannot finish a daily quest', () {
      final today = '2026-12-25';
      final a = DailyQuestService.buildTodayQuests(
        entries: const [],
        pomodoroSessions: withoutCancelled,
        claimedIds: const {},
        now: DateTime(2026, 12, 25, 12),
      );
      final b = DailyQuestService.buildTodayQuests(
        entries: const [],
        pomodoroSessions: withCancelled,
        claimedIds: const {},
        now: DateTime(2026, 12, 25, 12),
      );
      expect(
        b.map((q) => q.current).toList(),
        a.map((q) => q.current).toList(),
      );
    });
  });
}
