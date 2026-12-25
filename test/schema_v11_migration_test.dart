import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The v11 step, run against a real SQLite database shaped like v10 (#101).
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

  /// A v10 database: every table it had, and no countdowns.
  Future<Database> openV10() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''
      CREATE TABLE journal_entries (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        hour INTEGER NOT NULL,
        text TEXT NOT NULL,
        category TEXT NOT NULL,
        mood TEXT,
        source TEXT NOT NULL DEFAULT 'user',
        observed_at INTEGER,
        goal_id TEXT,
        synced_to_calendar INTEGER DEFAULT 0,
        calendar_event_id TEXT,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE goals (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        target_hours INTEGER NOT NULL,
        logged_hours INTEGER NOT NULL,
        logged_minutes INTEGER NOT NULL DEFAULT 0,
        deadline TEXT,
        last_worked_date TEXT,
        updated_at INTEGER NOT NULL DEFAULT 0,
        deleted_at INTEGER
      )
    ''');
    await db.insert('goals', {
      'id': 'g1',
      'title': 'هدف قديم',
      'category': 'عمل',
      'target_hours': 10,
      'logged_hours': 2,
      'updated_at': 100,
    });
    return db;
  }

  test('an older database upgrades with the countdown table created', () async {
    final db = await openV10();
    addTearDown(db.close);

    await DatabaseService.applyV11Upgrade(db);

    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'countdowns'",
    );
    expect(tables, hasLength(1));

    // The rows the database already had are untouched.
    final goals = await db.query('goals');
    expect(goals, hasLength(1));
    expect(Goal.fromDbMap(goals.single).title, 'هدف قديم');

    await db.insert('countdowns', {
      'id': 'c1',
      'title': 'امتحان',
      'date': '2027-01-14',
      'position': 0,
      'updated_at': 200,
    });
    final rows = await db.query('countdowns');
    expect(rows, hasLength(1));
    final countdown = Countdown.fromDbMap(rows.single);
    expect(countdown.title, 'امتحان');
    expect(countdown.emoji, isNull);
    expect(countdown.deletedAt, isNull);
  });

  test('the step is safe twice', () async {
    final db = await openV10();
    addTearDown(db.close);

    await DatabaseService.applyV11Upgrade(db);
    await db.insert('countdowns', {
      'id': 'c1',
      'title': 'امتحان',
      'date': '2027-01-14',
      'updated_at': 200,
    });
    // Running the ladder step again must not throw and must not lose the row.
    await DatabaseService.applyV11Upgrade(db);

    final rows = await db.query('countdowns');
    expect(rows, hasLength(1));
    final indexes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index' "
      "AND name = 'idx_countdowns_date'",
    );
    expect(indexes, hasLength(1));
  });
}
