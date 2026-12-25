import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The telemetry step, run against a real SQLite database shaped like v16
/// (#92).
///
/// What this file is here to hold: a row that predates the step reads back
/// null on every signal, the step is safe to run twice, and the one thing it
/// writes is a provenance marker rather than a measurement.
void main() {
  // No skip path: without the FFI library this file fails rather than passing
  // on a line of output (#118).
  setUpAll(() async {
    sqfliteFfiInit();
    final probe = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await probe.close();
  });

  /// The columns a v16 `pomodoro_sessions` has, in full.
  const v16Columns = '''
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL,
    started_at INTEGER NOT NULL,
    duration_minutes INTEGER NOT NULL,
    planned_minutes INTEGER,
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

  Future<Database> openV16() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('CREATE TABLE pomodoro_sessions ($v16Columns)');
    await db.insert('pomodoro_sessions', {
      'id': 'p_live_old',
      'date': '2026-12-20',
      'started_at': 1766000000000,
      'duration_minutes': 25,
      'planned_minutes': 25,
      'task_text': 'مراجعة',
      'is_manual': 0,
      'xp_earned': 40,
      'hard_mode': 0,
      'updated_at': 1766000000000,
    });
    await db.insert('pomodoro_sessions', {
      'id': 'p_manual_old',
      'date': '2026-12-21',
      'started_at': 1766100000000,
      'duration_minutes': 30,
      'task_text': 'يدوي',
      'is_manual': 1,
      'xp_earned': 0,
      'hard_mode': 0,
      'updated_at': 1766100000000,
    });
    return db;
  }

  test('every telemetry column exists and a v16 row reads back null', () async {
    final db = await openV16();
    addTearDown(db.close);

    await DatabaseService.applyV17Upgrade(db);

    final columns = await db.rawQuery('PRAGMA table_info(pomodoro_sessions)');
    final names = columns.map((c) => c['name']).toSet();
    for (final name in const [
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
      expect(names, contains(name), reason: '$name should be added by v17');
    }

    final row = (await db.query(
      'pomodoro_sessions',
      where: "id = 'p_live_old'",
    )).single;
    final session = PomodoroSession.fromDbMap(row);
    expect(session.pauseCount, isNull);
    expect(session.totalPauseSec, isNull);
    expect(session.awayCount, isNull);
    expect(session.awaySec, isNull);
    expect(session.endedReason, isNull);
    expect(session.breakSkipped, isNull);
    expect(session.localHour, isNull);
    expect(session.dayOfWeek, isNull);
    expect(session.energyRating, isNull);
    expect(session.suggestedMinutes, isNull);
    expect(session.longestFocusSec, isNull);
    expect(session.timeToFirstPauseSec, isNull);
    expect(session.sessionsTodayBefore, isNull);
    expect(session.focusMinutesTodayBefore, isNull);
    expect(session.utcOffsetMin, isNull);
    expect(session.telemetryVersion, isNull);
    expect(session.unfocusedSec, isNull);
    expect(session.platform, isNull);
    // The one column the step fills, and it records an absence.
    expect(session.telemetrySource, PomodoroSession.sourceLegacy);
    // A legacy row keeps counting as a session exactly as it does today.
    expect(session.countsAsSession, isTrue);
  });

  test('a hand-logged row is marked manual, not legacy', () async {
    final db = await openV16();
    addTearDown(db.close);

    await DatabaseService.applyV17Upgrade(db);

    final session = PomodoroSession.fromDbMap(
      (await db.query(
        'pomodoro_sessions',
        where: "id = 'p_manual_old'",
      )).single,
    );
    expect(session.telemetrySource, PomodoroSession.sourceManual);
    expect(session.countsAsSession, isTrue);
  });

  test('running the step twice is a no-op', () async {
    final db = await openV16();
    addTearDown(db.close);

    await DatabaseService.applyV17Upgrade(db);
    await DatabaseService.applyV17Upgrade(db);

    final columns = await db.rawQuery('PRAGMA table_info(pomodoro_sessions)');
    final names = columns.map((c) => c['name']).toList();
    expect(names.where((n) => n == 'pause_count'), hasLength(1));
    expect(names.where((n) => n == 'telemetry_source'), hasLength(1));
    // The backfill is scoped to rows that have no marker, so the second run
    // cannot overwrite what the first one wrote.
    final rows = await db.query('pomodoro_sessions');
    expect(rows, hasLength(2));
    expect(
      rows.map((r) => r['telemetry_source']),
      [PomodoroSession.sourceLegacy, PomodoroSession.sourceManual],
    );
  });

  test('a live row written after the step keeps a real zero', () async {
    final db = await openV16();
    addTearDown(db.close);
    await DatabaseService.applyV17Upgrade(db);
    await DatabaseService.applyV18Upgrade(db);

    final session = PomodoroSession(
      id: 'p_new',
      date: '2026-12-25',
      startedAt: 1766600000000,
      durationMinutes: 25,
      plannedMinutes: 25,
      pauseCount: 0,
      totalPauseSec: 0,
      awayCount: 0,
      awaySec: 0,
      endedReason: PomodoroSession.reasonCompleted,
      localHour: 17,
      dayOfWeek: 5,
      telemetrySource: PomodoroSession.sourceLive,
      longestFocusSec: 1500,
      timeToFirstPauseSec: null,
      sessionsTodayBefore: 0,
      focusMinutesTodayBefore: 0,
      utcOffsetMin: 120,
      telemetryVersion: PomodoroSession.telemetryVersionCurrent,
      platform: 'android',
    );
    await db.insert('pomodoro_sessions', session.toDbMap());

    final back = PomodoroSession.fromDbMap(
      (await db.query('pomodoro_sessions', where: "id = 'p_new'")).single,
    );
    // Zero is a measurement and survives as zero.
    expect(back.pauseCount, 0);
    expect(back.totalPauseSec, 0);
    expect(back.awayCount, 0);
    expect(back.sessionsTodayBefore, 0);
    expect(back.focusMinutesTodayBefore, 0);
    // No pause is not a pause at zero seconds.
    expect(back.timeToFirstPauseSec, isNull);
    expect(back.endedReason, PomodoroSession.reasonCompleted);
    expect(back.countsAsSession, isTrue);
  });

  test('a cancelled row does not count as a session', () async {
    final db = await openV16();
    addTearDown(db.close);
    await DatabaseService.applyV17Upgrade(db);
    await DatabaseService.applyV18Upgrade(db);

    await db.insert(
      'pomodoro_sessions',
      PomodoroSession(
        id: 'p_cancelled',
        date: '2026-12-25',
        startedAt: 1766600000000,
        durationMinutes: 3,
        plannedMinutes: 25,
        endedReason: PomodoroSession.reasonCancelled,
        telemetrySource: PomodoroSession.sourceLive,
        telemetryVersion: PomodoroSession.telemetryVersionCurrent,
      ).toDbMap(),
    );

    final back = PomodoroSession.fromDbMap(
      (await db.query(
        'pomodoro_sessions',
        where: "id = 'p_cancelled'",
      )).single,
    );
    expect(back.endedReason, PomodoroSession.reasonCancelled);
    expect(back.countsAsSession, isFalse);
  });

  test('the version this build writes is the constant, not a literal', () {
    // #92 leaves the number to whoever applies the patch; the point of the
    // test is that there is one place to change.
    expect(DatabaseService.schemaVersion, greaterThanOrEqualTo(17));
  });
}
