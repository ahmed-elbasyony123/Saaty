import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The v12 step, run against a real SQLite database shaped like v10 (#98).
///
/// The point of the step is that it invents nothing: a session written before
/// the column existed reads back NULL, not 0.
void main() {
  // No skip path on purpose. When the FFI SQLite library is missing this file
  // has to FAIL, not print a line and pass: a migration test that quietly skips
  // is how a fresh install that could not open its database reached main
  // (#118). CI installs libsqlite3-dev so this always runs there.
  setUpAll(() async {
    sqfliteFfiInit();
    final probe = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await probe.close();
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
    final db = await openV10();
    addTearDown(db.close);

    await DatabaseService.applyV12Upgrade(db);

    final row = (await db.query('pomodoro_sessions')).single;
    expect(row['planned_minutes'], isNull);
    expect(row['duration_minutes'], 25, reason: 'nothing else moved');
    expect(PomodoroSession.fromDbMap(row).plannedMinutes, isNull);
  });

  test('a row written after the upgrade carries both lengths', () async {
    final db = await openV10();
    addTearDown(db.close);

    await DatabaseService.applyV12Upgrade(db);
    // Every step after this one runs before a real build writes a row, and
    // `toDbMap` writes the columns they add (#92). Without this the insert
    // names columns this fixture has not created.
    await DatabaseService.applyV17Upgrade(db);
    await DatabaseService.applyV18Upgrade(db);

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
