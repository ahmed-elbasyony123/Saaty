import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Schema v18: nullable `handoff_count` on `pomodoro_sessions`.
void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    final probe = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await probe.close();
  });

  const v17Columns = '''
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL,
    started_at INTEGER NOT NULL,
    duration_minutes INTEGER NOT NULL,
    planned_minutes INTEGER,
    pause_count INTEGER,
    total_pause_sec INTEGER,
    away_count INTEGER,
    away_sec INTEGER,
    ended_reason TEXT,
    break_skipped INTEGER,
    local_hour INTEGER,
    day_of_week INTEGER,
    energy_rating INTEGER,
    telemetry_source TEXT,
    suggested_minutes INTEGER,
    longest_focus_sec INTEGER,
    time_to_first_pause_sec INTEGER,
    sessions_today_before INTEGER,
    focus_minutes_today_before INTEGER,
    utc_offset_min INTEGER,
    telemetry_version INTEGER,
    unfocused_sec INTEGER,
    platform TEXT,
    goal_id TEXT,
    milestone_id TEXT,
    task_text TEXT NOT NULL,
    is_manual INTEGER NOT NULL DEFAULT 0,
    xp_earned INTEGER NOT NULL DEFAULT 0,
    hard_mode INTEGER NOT NULL DEFAULT 0,
    segments_json TEXT,
    updated_at INTEGER,
    deleted_at INTEGER
  ''';

  Future<Database> openV17() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('CREATE TABLE pomodoro_sessions ($v17Columns)');
    await db.insert('pomodoro_sessions', {
      'id': 'p_v17_old',
      'date': '2026-12-24',
      'started_at': 1766500000000,
      'duration_minutes': 25,
      'planned_minutes': 25,
      'ended_reason': PomodoroSession.reasonCompleted,
      'telemetry_source': PomodoroSession.sourceLive,
      'platform': 'android',
      'task_text': 'مذاكرة',
      'is_manual': 0,
      'xp_earned': 40,
      'hard_mode': 0,
      'updated_at': 1766500000000,
    });
    return db;
  }

  test('v17 upgrades cleanly, pre-existing row reads null handoffCount', () async {
    final db = await openV17();
    addTearDown(db.close);

    await DatabaseService.applyV18Upgrade(db);
    // Running twice must be a safe no-op.
    await DatabaseService.applyV18Upgrade(db);

    final columns = await db.rawQuery('PRAGMA table_info(pomodoro_sessions)');
    expect(columns.map((c) => c['name']), contains('handoff_count'));

    final oldRow = (await db.query(
      'pomodoro_sessions',
      where: "id = 'p_v17_old'",
    )).single;
    expect(PomodoroSession.fromDbMap(oldRow).handoffCount, isNull);
  });

  test('new row with handoffCount round-trips through SQLite', () async {
    final db = await openV17();
    addTearDown(db.close);
    await DatabaseService.applyV18Upgrade(db);

    final session = PomodoroSession(
      id: 'p_v18_handoff',
      date: '2026-12-25',
      startedAt: 1766600000000,
      durationMinutes: 25,
      plannedMinutes: 25,
      endedReason: PomodoroSession.reasonCompleted,
      telemetrySource: PomodoroSession.sourceLive,
      platform: 'android',
      handoffCount: 2,
      taskText: 'تركيز',
    );
    await db.insert('pomodoro_sessions', session.toDbMap());

    final stored = (await db.query(
      'pomodoro_sessions',
      where: "id = 'p_v18_handoff'",
    )).single;
    expect(PomodoroSession.fromDbMap(stored).handoffCount, 2);
  });

  test('CloudSyncService round-trips handoffCount for null and non-null', () {
    final settings = AppSettings(syncUserId: 'user_test');
    for (final count in [null, 0, 2]) {
      final session = PomodoroSession(
        id: 'p_sync_$count',
        date: '2026-12-25',
        startedAt: 1766600000000,
        durationMinutes: 25,
        handoffCount: count,
        taskText: 'تقرير',
      );
      final remote = CloudSyncService.pomodoroToRemote(session, settings);
      expect(remote['handoff_count'], count);

      final parsed = CloudSyncService.pomodoroFromRemote(remote, settings);
      expect(parsed.needsPassphrase, isFalse);
      expect(parsed.session!.handoffCount, count);
    }
  });
}
