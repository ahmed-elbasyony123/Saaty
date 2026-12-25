import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The habit tracker's ladder step (#103), run against a real SQLite database.
///
/// The step number is [DatabaseService.schemaVersion]: the next free
/// number on this branch, assigned by the shipper at apply time, so the test
/// reads the constant instead of hardcoding a version.
void main() {
  var ffiReady = false;

  setUpAll(() async {
    try {
      sqfliteFfiInit();
      final probe = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await probe.close();
      ffiReady = true;
    } catch (e) {
      // ignore: avoid_print
      print('habit schema migration tests skipped: FFI SQLite unavailable ($e)');
    }
  });

  Future<Database> openFresh() =>
      databaseFactoryFfi.openDatabase(inMemoryDatabasePath);

  test('the step creates both tables and the one-a-day index', () async {
    if (!ffiReady) return;
    final db = await openFresh();

    await DatabaseService.applyHabitsUpgrade(db);

    final tables = await db.query(
      'sqlite_master',
      where: 'type = ?',
      whereArgs: ['table'],
      columns: ['name'],
    );
    final names = tables.map((r) => r['name'] as String).toSet();
    expect(names, containsAll(<String>['habits', 'habit_checkins']));

    final indexes = await db.query(
      'sqlite_master',
      where: 'type = ?',
      whereArgs: ['index'],
      columns: ['name'],
    );
    expect(
      indexes.map((r) => r['name'] as String),
      contains('idx_habit_checkins_day'),
    );

    await db.close();
  });

  test('running the step twice is a no-op and keeps the rows', () async {
    if (!ffiReady) return;
    final db = await openFresh();

    await DatabaseService.applyHabitsUpgrade(db);
    final habit = Habit(
      id: 'h1',
      name: 'رياضة',
      emoji: '🏃',
      targetPerWeek: 3,
    );
    await db.insert('habits', habit.toDbMap());
    await db.insert(
      'habit_checkins',
      HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25').toDbMap(),
    );

    // A second run of the same step must not throw and must not drop rows.
    await DatabaseService.applyHabitsUpgrade(db);

    final habits = await db.query('habits');
    final checkins = await db.query('habit_checkins');
    expect(habits, hasLength(1));
    expect(checkins, hasLength(1));
    expect(Habit.fromDbMap(habits.single).name, 'رياضة');

    await db.close();
  });

  test('the unique index refuses a second row for the same habit and day',
      () async {
    if (!ffiReady) return;
    final db = await openFresh();
    await DatabaseService.applyHabitsUpgrade(db);

    await db.insert(
      'habit_checkins',
      HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25').toDbMap(),
    );

    // A different id for the same (habit, day) is what a sloppy writer would
    // produce; the index is what stops it, not the UI.
    await expectLater(
      db.insert(
        'habit_checkins',
        {
          'id': 'some_other_id',
          'habit_id': 'h1',
          'date': '2026-12-25',
          'updated_at': 1,
        },
      ),
      throwsA(isA<DatabaseException>()),
    );

    await db.close();
  });

  test('a habit row survives a round trip through the real table', () async {
    if (!ffiReady) return;
    final db = await openFresh();
    await DatabaseService.applyHabitsUpgrade(db);

    final habit = Habit(
      id: 'h1',
      name: 'قراءة',
      emoji: '📚',
      targetPerWeek: 5,
      position: 1,
      updatedAt: 777,
    );
    await db.insert('habits', habit.toDbMap());

    final row = (await db.query('habits')).single;
    final back = Habit.fromDbMap(row);
    expect(back.name, 'قراءة');
    expect(back.emoji, '📚');
    expect(back.targetPerWeek, 5);
    expect(back.updatedAt, 777);

    // Archiving is a column, not a delete.
    await db.update(
      'habits',
      {'archived_at': 999},
      where: 'id = ?',
      whereArgs: ['h1'],
    );
    final archived = Habit.fromDbMap((await db.query('habits')).single);
    expect(archived.isArchived, isTrue);
    expect(archived.isDeleted, isFalse);

    await db.close();
  });
}
