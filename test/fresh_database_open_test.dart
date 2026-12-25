import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A brand-new database has to open.
///
/// Every other migration test in the suite starts from an older version and
/// runs one step against it, which is why none of them caught #118: `onCreate`
/// built `pomodoro_sessions` with `planned_minutes` and then the v12 step added
/// the same column again, so a fresh install died on first launch with
/// `duplicate column name: planned_minutes` while every upgraded install was
/// fine.
///
/// This test opens a database from nothing, at the schema this build writes,
/// and reads from it. It is the one shape the ladder has to get right and the
/// one no upgrade test can see.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var ffiReady = false;
  setUpAll(() async {
    try {
      sqfliteFfiInit();
      final probe = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await probe.close();
      ffiReady = true;
    } catch (e) {
      // ignore: avoid_print
      print('fresh database tests skipped: FFI SQLite unavailable ($e)');
    }
  });

  test('a fresh database opens at the current schema and can be read', () async {
    if (!ffiReady) return;
    databaseFactory = databaseFactoryFfi;
    final dir = await getDatabasesPath();
    for (final suffix in ['', '-journal', '-wal', '-shm']) {
      final stale = File('$dir/saaty_v2.db$suffix');
      if (await stale.exists()) await stale.delete();
    }
    expect(
      await File('$dir/saaty_v2.db').exists(),
      isFalse,
      reason: 'the point is to start from nothing',
    );

    final db = await DatabaseService.instance.database;

    // Reading from the tables the ladder touches proves the store is usable,
    // not merely that openDatabase returned.
    for (final table in [
      'journal_entries',
      'goals',
      'goal_milestones',
      'pomodoro_sessions',
      'health_logs',
      'countdowns',
    ]) {
      final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM $table');
      expect(rows.single['c'], 0, reason: '$table exists and is empty');
    }

    // The columns the ladder added have to be there on a fresh install too.
    final pomoColumns = await db.rawQuery('PRAGMA table_info(pomodoro_sessions)');
    expect(
      pomoColumns.map((c) => c['name']),
      containsAll(<String>[
        'planned_minutes',
        'segments_json',
        'updated_at',
        'deleted_at',
      ]),
    );
    final milestoneColumns = await db.rawQuery(
      'PRAGMA table_info(goal_milestones)',
    );
    expect(
      milestoneColumns.map((c) => c['name']),
      containsAll(<String>['priority', 'due_date', 'due_time', 'recurrence']),
    );

    expect(await db.getVersion(), DatabaseService.schemaVersion);
  });
}
