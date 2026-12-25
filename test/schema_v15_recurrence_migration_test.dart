import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The recurrence step, run against a real SQLite database shaped like v14
/// (#102). v14 is #104's quick add, which is what this step meets in the field;
/// the columns before that are the same shape v13 had.
///
/// The point of the step is that it invents nothing — a subtask written before
/// the columns existed reads back null for both — and that running it twice is
/// a no-op, so a half-applied upgrade can be retried.
void main() {
  // No skip path: without the FFI library this file fails rather than passing
  // on a line of output (#118).
  setUpAll(() async {
    sqfliteFfiInit();
    final probe = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await probe.close();
  });

  Future<Database> openV14() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''
      CREATE TABLE goal_milestones (
        id TEXT PRIMARY KEY,
        goal_id TEXT NOT NULL,
        text TEXT NOT NULL,
        done INTEGER NOT NULL,
        spent_minutes INTEGER NOT NULL DEFAULT 0,
        position INTEGER NOT NULL DEFAULT 0,
        priority INTEGER,
        due_date TEXT,
        due_time TEXT,
        recurrence TEXT
      )
    ''');
    await db.insert('goal_milestones', {
      'id': 'm_old',
      'goal_id': 'g1',
      'text': 'قديمة',
      'done': 1,
      'spent_minutes': 30,
      'position': 0,
      'priority': 2,
    });
    return db;
  }

  test('a v14 subtask reads back a null rule and a null completion', () async {
        final db = await openV14();
    addTearDown(db.close);

    await DatabaseService.applyV15Upgrade(db);

    final row = (await db.query('goal_milestones')).single;
    expect(row['recurrence_rule'], isNull);
    expect(row['completed_at'], isNull);

    final milestone = GoalMilestone.fromDbMap(row);
    expect(milestone.recurrence, isNull,
        reason: 'an absent rule must never read as daily');
    expect(milestone.completedAt, isNull);
    expect(milestone.done, isTrue, reason: 'nothing else moved');
    expect(milestone.priority, 2);
  });

  test('running the step twice is a no-op', () async {
        final db = await openV14();
    addTearDown(db.close);

    await DatabaseService.applyV15Upgrade(db);
    await DatabaseService.applyV15Upgrade(db);

    final columns = await db.rawQuery('PRAGMA table_info(goal_milestones)');
    final names = columns.map((c) => c['name']).toList();
    expect(names.where((n) => n == 'recurrence_rule'), hasLength(1));
    expect(names.where((n) => n == 'completed_at'), hasLength(1));
    expect((await db.query('goal_milestones')).single['text'], 'قديمة');
  });

  test('a rule and a completion survive the round trip through the row',
      () async {
        final db = await openV14();
    addTearDown(db.close);
    await DatabaseService.applyV15Upgrade(db);

    await db.insert(
      'goal_milestones',
      GoalMilestone(
        id: 'm_new',
        goalId: 'g1',
        text: 'مراجعة أسبوعية',
        recurrence: RecurrenceRule.weekly([1, 4]),
        completedAt: '2026-12-25',
      ).toDbMap(),
    );

    final row = (await db.query(
      'goal_milestones',
      where: 'id = ?',
      whereArgs: ['m_new'],
    )).single;
    final back = GoalMilestone.fromDbMap(row);
    expect(back.recurrence, RecurrenceRule.weekly([1, 4]));
    expect(back.completedAt, '2026-12-25');
  });
}
