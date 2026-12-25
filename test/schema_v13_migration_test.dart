import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The v13 ladder step, run against a real SQLite database shaped like v12.
///
/// v12 is the planned length of a session (#98). Its step lands before this one
/// in the ladder, so a v12 database is the one this upgrade meets in the field;
/// the step is `if (oldVersion < 13) await applyV13Upgrade(db)`, which also
/// covers a v10 or v11 database that skipped straight to 13.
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
      print('schema v13 migration tests skipped: FFI SQLite unavailable ($e)');
    }
  });

  Future<Database> openV11() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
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
    // v11 shape: no priority column yet.
    await db.execute('''
      CREATE TABLE goal_milestones (
        id TEXT PRIMARY KEY,
        goal_id TEXT NOT NULL,
        text TEXT NOT NULL,
        done INTEGER NOT NULL,
        spent_minutes INTEGER NOT NULL DEFAULT 0,
        position INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.insert('goals', {
      'id': 'g1',
      'title': 'إطلاق التطبيق',
      'category': 'عمل',
      'target_hours': 20,
      'logged_hours': 2,
      'logged_minutes': 145,
      'updated_at': 100,
    });
    await db.insert('goal_milestones', {
      'id': 'm1',
      'goal_id': 'g1',
      'text': 'أول خطوة',
      'done': 1,
      'spent_minutes': 50,
      'position': 0,
    });
    await db.insert('goal_milestones', {
      'id': 'm2',
      'goal_id': 'g1',
      'text': 'تاني خطوة',
      'done': 0,
      'spent_minutes': 0,
      'position': 1,
    });
    return db;
  }

  test('every existing subtask upgrades with no priority', () async {
    if (!ffiReady) return;
    final db = await openV11();
    addTearDown(db.close);

    await DatabaseService.applyV13Upgrade(db);

    final rows = await db.query('goal_milestones', orderBy: 'position ASC');
    expect(rows, hasLength(2));
    final milestones = rows.map(GoalMilestone.fromDbMap).toList();
    expect(milestones.map((m) => m.id), ['m1', 'm2']);
    // Null, not P4 and not P3: nothing was ranked, so nothing claims a rank.
    expect(milestones.every((m) => m.priority == null), isTrue);
    // The rest of the row is untouched.
    expect(milestones.first.text, 'أول خطوة');
    expect(milestones.first.done, isTrue);
    expect(milestones.first.spentMinutes, 50);
  });

  test('running the upgrade twice is safe', () async {
    if (!ffiReady) return;
    final db = await openV11();
    addTearDown(db.close);

    await DatabaseService.applyV13Upgrade(db);
    await DatabaseService.applyV13Upgrade(db);

    final columns = await db.rawQuery('PRAGMA table_info(goal_milestones)');
    final priorityColumns =
        columns.where((c) => c['name'] == 'priority').toList();
    expect(priorityColumns, hasLength(1));
    expect(await db.query('goal_milestones'), hasLength(2));
  });

  test('the upgraded column stores P1..P4 and clears back to null', () async {
    if (!ffiReady) return;
    final db = await openV11();
    addTearDown(db.close);

    await DatabaseService.applyV13Upgrade(db);

    await db.update(
      'goal_milestones',
      {'priority': 4},
      where: 'id = ?',
      whereArgs: ['m2'],
    );
    var milestone = GoalMilestone.fromDbMap(
      (await db.query('goal_milestones', where: "id = 'm2'")).single,
    );
    expect(milestone.priority, 4);

    await db.update(
      'goal_milestones',
      {'priority': null},
      where: 'id = ?',
      whereArgs: ['m2'],
    );
    milestone = GoalMilestone.fromDbMap(
      (await db.query('goal_milestones', where: "id = 'm2'")).single,
    );
    expect(milestone.priority, isNull);
  });
}
