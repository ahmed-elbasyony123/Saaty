import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The v12 step, run against a real SQLite database shaped like v10 (#98).
///
/// The point of the step is that it invents nothing: a session written before
/// the column existed reads back NULL, not 0.
void main() {
  // The FFI SQLite library is not on every machine that runs the suite (it is
  // missing on a bare Linux container). When it is absent the tests say so and
  // pass rather than failing for a reason unrelated to the migration.
  var ffiReady = false;
  setUpAll(() async {
    try {
      sqfliteFfiInit();
      final probe = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await probe.close();
      ffiReady = true;
    } catch (e) {
      // ignore: avoid_print
      print('schema v12 migration tests skipped: FFI SQLite unavailable ($e)');
    }
  });

  Future<Database> openV10() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''
      CREATE TABLE pomodoro_sessions (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        started_at INTEGER NOT NULL,
        duration_minutes INTEGER NOT NULL,
        goal_id TEXT,
        milestone_id TEXT,
        task_text TEXT NOT NULL,
        is_manual INTEGER NOT NULL DEFAULT 0,
        xp_earned INTEGER NOT NULL DEFAULT 0,
        hard_mode INTEGER NOT NULL DEFAULT 0,
        segments_json TEXT,
        updated_at INTEGER,
        deleted_at INTEGER
      )
    ''');
    await db.insert('pomodoro_sessions', {
      'id': 'p_old',
      'date': '2026-12-20',
      'started_at': 1000,
      'duration_minutes': 25,
      'task_text': 'قديمة',
      'updated_at': 1000,
    });
    return db;
  }

  test('a v10 row reads back a null planned length, never zero', () async {
    if (!ffiReady) return;
    final db = await openV10();
    addTearDown(db.close);

    await DatabaseService.applyV12Upgrade(db);

    final row = (await db.query('pomodoro_sessions')).single;
    expect(row['planned_minutes'], isNull);
    expect(row['duration_minutes'], 25, reason: 'nothing else moved');
    expect(PomodoroSession.fromDbMap(row).plannedMinutes, isNull);
  });

  test('a row written after the upgrade carries both lengths', () async {
    if (!ffiReady) return;
    final db = await openV10();
    addTearDown(db.close);

    await DatabaseService.applyV12Upgrade(db);

    await db.insert(
      'pomodoro_sessions',
      PomodoroSession(
        id: 'p_new',
        date: '2026-12-25',
        startedAt: 2000,
        durationMinutes: 52,
        plannedMinutes: 50,
        taskText: 'شغل',
        updatedAt: 2000,
      ).toDbMap(),
    );

    final row = (await db.query(
      'pomodoro_sessions',
      where: 'id = ?',
      whereArgs: ['p_new'],
    )).single;
    expect(row['planned_minutes'], 50);
    expect(row['duration_minutes'], 52);
  });
}
