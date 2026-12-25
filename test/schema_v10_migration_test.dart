import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The v10 rebuild, run against a real SQLite database shaped like v9.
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

  Future<Database> openV9() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''
      CREATE TABLE journal_entries (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        hour INTEGER NOT NULL,
        text TEXT NOT NULL,
        category TEXT NOT NULL,
        mood TEXT NOT NULL,
        goal_id TEXT,
        synced_to_calendar INTEGER DEFAULT 0,
        calendar_event_id TEXT,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_entries_date_hour ON journal_entries (date, hour)',
    );
    await db.execute('''
      CREATE TABLE health_logs (
        date TEXT PRIMARY KEY,
        sleep_hours REAL NOT NULL,
        steps INTEGER NOT NULL,
        activity_minutes INTEGER NOT NULL,
        updated_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.insert('journal_entries', {
      'id': 'e1',
      'date': '2026-01-05',
      'hour': 9,
      'text': 'شغل',
      'category': 'عمل',
      'mood': '🔥',
      'updated_at': 100,
    });
    await db.insert('health_logs', {
      'date': '2026-01-05',
      'sleep_hours': 7.5,
      'steps': 100,
      'activity_minutes': 20,
      'updated_at': 100,
    });
    return db;
  }

  test('an existing entry and health row survive the rebuild', () async {
    final db = await openV9();
    addTearDown(db.close);

    await DatabaseService.applyV10Upgrade(db);

    final entries = await db.query('journal_entries');
    expect(entries, hasLength(1));
    final entry = JournalEntry.fromDbMap(entries.single);
    expect(entry.id, 'e1');
    expect(entry.mood, '🔥');
    expect(entry.source, JournalEntry.sourceUser);
    expect(entry.observedAt, isNull);

    final health = await db.query('health_logs');
    expect(health, hasLength(1));
    expect(HealthLog.fromDbMap(health.single).sleepHours, 7.5);
  });

  test('the rebuilt tables accept a missing mood and a missing sleep', () async {
    final db = await openV9();
    addTearDown(db.close);

    await DatabaseService.applyV10Upgrade(db);

    await db.insert('journal_entries', {
      'id': 'e2',
      'date': '2026-01-06',
      'hour': 10,
      'text': 'شغل',
      'category': 'غير مصنف',
      'mood': null,
      'observed_at': 1234,
      'updated_at': 200,
    });
    await db.insert('health_logs', {
      'date': '2026-01-06',
      'sleep_hours': null,
      'steps': 0,
      'activity_minutes': 0,
      'updated_at': 200,
    });

    final entry = JournalEntry.fromDbMap(
      (await db.query('journal_entries', where: "id = 'e2'")).single,
    );
    expect(entry.mood, isNull);
    expect(entry.focusScore, isNull);
    expect(entry.observedAt, 1234);
    expect(entry.source, JournalEntry.sourceUser);

    final health = HealthLog.fromDbMap(
      (await db.query('health_logs', where: "date = '2026-01-06'")).single,
    );
    expect(health.sleepHours, isNull);
  });

  test('the (date, hour) index is rebuilt, so a slot lookup still works', () async {
    final db = await openV9();
    addTearDown(db.close);

    await DatabaseService.applyV10Upgrade(db);

    final indexes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index' "
      "AND name = 'idx_entries_date_hour'",
    );
    expect(indexes, hasLength(1));
  });
}
