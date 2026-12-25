import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The quick-add ladder step (#104), run against a real SQLite database shaped
/// like the version before it: a goal_milestones table with priority but with
/// no due_date, due_time or recurrence.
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

  Future<Database> openBeforeQuickAdd() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''
      CREATE TABLE goal_milestones (
        id TEXT PRIMARY KEY,
        goal_id TEXT NOT NULL,
        text TEXT NOT NULL,
        done INTEGER NOT NULL,
        spent_minutes INTEGER NOT NULL DEFAULT 0,
        position INTEGER NOT NULL DEFAULT 0,
        priority INTEGER
      )
    ''');
    await db.insert('goal_milestones', {
      'id': 'm1',
      'goal_id': 'g1',
      'text': 'خطوة قديمة',
      'done': 0,
      'spent_minutes': 30,
      'position': 0,
      'priority': 2,
    });
    return db;
  }

  test('an existing subtask upgrades with no date, time or rule', () async {
    final db = await openBeforeQuickAdd();
    addTearDown(db.close);

    await DatabaseService.applyQuickAddUpgrade(db);

    final rows = await db.query('goal_milestones');
    expect(rows, hasLength(1));
    final milestone = GoalMilestone.fromDbMap(rows.single);
    expect(milestone.dueDate, isNull);
    expect(milestone.dueTime, isNull);
    expect(milestone.recurrence, isNull);
    // Nothing else about the row moved.
    expect(milestone.text, 'خطوة قديمة');
    expect(milestone.priority, 2);
    expect(milestone.spentMinutes, 30);
  });

  test('running the step twice is safe', () async {
    final db = await openBeforeQuickAdd();
    addTearDown(db.close);

    await DatabaseService.applyQuickAddUpgrade(db);
    await DatabaseService.applyQuickAddUpgrade(db);

    final columns = await db.rawQuery('PRAGMA table_info(goal_milestones)');
    final names = columns.map((c) => c['name']).toList();
    expect(names.where((n) => n == 'due_date'), hasLength(1));
    expect(names.where((n) => n == 'due_time'), hasLength(1));
    expect(names.where((n) => n == 'recurrence'), hasLength(1));
    expect(await db.query('goal_milestones'), hasLength(1));
  });

  test('the new columns store a schedule and clear back to null', () async {
    final db = await openBeforeQuickAdd();
    addTearDown(db.close);

    await DatabaseService.applyQuickAddUpgrade(db);
    // The recurrence step follows this one in every real upgrade, and the row
    // this test writes goes through toDbMap, which writes that step's columns
    // too (#102).
    await DatabaseService.applyV15Upgrade(db);

    final rule = RecurrenceRule.everyNDays(14);
    final milestone = GoalMilestone(
      id: 'm2',
      goalId: 'g1',
      text: 'مهمة',
      dueDate: '2026-12-26',
      dueTime: '17:00',
      recurrence: rule,
    );
    await db.insert('goal_milestones', milestone.toDbMap());

    var read = GoalMilestone.fromDbMap(
      (await db.query('goal_milestones', where: "id = 'm2'")).single,
    );
    expect(read.dueDate, '2026-12-26');
    expect(read.dueTime, '17:00');
    expect(read.recurrence, rule);

    await db.update(
      'goal_milestones',
      {'due_date': null, 'due_time': null, 'recurrence_rule': null},
      where: 'id = ?',
      whereArgs: ['m2'],
    );
    read = GoalMilestone.fromDbMap(
      (await db.query('goal_milestones', where: "id = 'm2'")).single,
    );
    expect(read.dueDate, isNull);
    expect(read.dueTime, isNull);
    expect(read.recurrence, isNull);
  });

  test('the version this build writes is the constant, not a literal', () {
    // #104 leaves the number to whoever applies the patch; the point of the
    // test is that there is one place to change.
    expect(DatabaseService.schemaVersion, greaterThanOrEqualTo(14));
  });
}
