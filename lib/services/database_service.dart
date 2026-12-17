import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/app_models.dart';
import 'app_log.dart';

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'saaty_v2.db');
    _db = await openDatabase(
      fullPath,
      version: 5,
      onCreate: (db, version) async {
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
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_entries_date_hour ON journal_entries (date, hour)',
        );
        await db.execute('''
          CREATE TABLE goals (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            category TEXT NOT NULL,
            target_hours INTEGER NOT NULL,
            logged_hours INTEGER NOT NULL,
            deadline TEXT,
            last_worked_date TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE goal_milestones (
            id TEXT PRIMARY KEY,
            goal_id TEXT NOT NULL,
            text TEXT NOT NULL,
            done INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE calendar_events (
            id TEXT PRIMARY KEY,
            date TEXT NOT NULL,
            start_hour INTEGER NOT NULL,
            end_hour INTEGER NOT NULL,
            title TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE health_logs (
            date TEXT PRIMARY KEY,
            sleep_hours REAL NOT NULL,
            steps INTEGER NOT NULL,
            activity_minutes INTEGER NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          try {
            await db.execute('ALTER TABLE goals ADD COLUMN last_worked_date TEXT');
          } catch (e, st) {
            logError('dbUpgrade<2', e, st);
          }
        }
        if (oldVersion < 3) {
          try {
            await db.execute('''
              CREATE TABLE IF NOT EXISTS health_logs (
                date TEXT PRIMARY KEY,
                sleep_hours REAL NOT NULL,
                steps INTEGER NOT NULL,
                activity_minutes INTEGER NOT NULL
              )
            ''');
          } catch (e, st) {
            logError('dbUpgrade<3', e, st);
          }
        }
        if (oldVersion < 4) {
          // Remove the demo rows that older versions inserted on first launch.
          try {
            await db.delete('journal_entries', where: "id LIKE 'e_seed_%'");
            await db.delete(
              'goal_milestones',
              where: "goal_id IN ('g1', 'g2')",
            );
            await db.delete('goals', where: "id IN ('g1', 'g2')");
          } catch (e, st) {
            logError('dbUpgrade<4', e, st);
          }
        }
        if (oldVersion < 5) {
          try {
            await db.execute(
              'ALTER TABLE journal_entries ADD COLUMN deleted_at INTEGER',
            );
          } catch (e, st) {
            logError('dbUpgrade<5', e, st);
          }
        }
      },
    );
    return _db!;
  }

  Future<List<JournalEntry>> getAllEntries() async {
    final db = await database;
    final rows = await db.query(
      'journal_entries',
      where: 'deleted_at IS NULL',
      orderBy: 'date DESC, hour DESC',
    );
    return rows.map(JournalEntry.fromDbMap).toList();
  }

  /// All rows, including soft-deleted ones. Used by cloud sync.
  Future<List<JournalEntry>> getAllEntriesForSync() async {
    final db = await database;
    final rows = await db.query('journal_entries');
    return rows.map(JournalEntry.fromDbMap).toList();
  }

  Future<List<JournalEntry>> searchEntries(String query) async {
    final db = await database;
    final q = '%${query.trim()}%';
    final rows = await db.query(
      'journal_entries',
      where: '(deleted_at IS NULL) AND (text LIKE ? OR category LIKE ?)',
      whereArgs: [q, q],
      orderBy: 'date DESC, hour DESC',
    );
    return rows.map(JournalEntry.fromDbMap).toList();
  }

  Future<void> upsertEntry(JournalEntry entry) async {
    final db = await database;
    if (entry.deletedAt == null) {
      await db.delete(
        'journal_entries',
        where: '(date = ? AND hour = ?) AND id != ? AND deleted_at IS NULL',
        whereArgs: [entry.date, entry.hour, entry.id],
      );
    }
    await db.insert(
      'journal_entries',
      entry.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Soft delete. The row stays as a tombstone so other devices get the delete.
  Future<void> deleteEntry(String id) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.update(
      'journal_entries',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Goal>> getAllGoals() async {
    final db = await database;
    final goalRows = await db.query('goals');
    final msRows = await db.query('goal_milestones');
    final msByGoal = <String, List<GoalMilestone>>{};
    for (final row in msRows) {
      final ms = GoalMilestone.fromDbMap(row);
      msByGoal.putIfAbsent(ms.goalId, () => []).add(ms);
    }
    return goalRows
        .map((r) => Goal.fromDbMap(r, milestones: msByGoal[r['id']] ?? []))
        .toList();
  }

  Future<void> upsertGoal(Goal goal) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'goals',
        goal.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete('goal_milestones', where: 'goal_id = ?', whereArgs: [goal.id]);
      for (final ms in goal.milestones) {
        await txn.insert(
          'goal_milestones',
          ms.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> deleteGoal(String goalId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('goal_milestones', where: 'goal_id = ?', whereArgs: [goalId]);
      await txn.delete('goals', where: 'id = ?', whereArgs: [goalId]);
    });
  }

  Future<List<CalendarEventItem>> getCalendarEventsForDate(String dateKey) async {
    final db = await database;
    final rows = await db.query(
      'calendar_events',
      where: 'date = ?',
      whereArgs: [dateKey],
      orderBy: 'start_hour ASC',
    );
    return rows.map(CalendarEventItem.fromDbMap).toList();
  }

  Future<void> replaceCalendarEventsForDate(
    String dateKey,
    List<CalendarEventItem> events,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('calendar_events', where: 'date = ?', whereArgs: [dateKey]);
      for (final ev in events) {
        await txn.insert(
          'calendar_events',
          ev.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<List<HealthLog>> getAllHealthLogs() async {
    final db = await database;
    final rows = await db.query('health_logs', orderBy: 'date DESC');
    return rows.map(HealthLog.fromDbMap).toList();
  }

  Future<void> upsertHealthLog(HealthLog log) async {
    final db = await database;
    await db.insert(
      'health_logs',
      log.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Deletes every local row: journal entries, goals, calendar cache and
  /// health logs. Used by "clear data" and "reset account".
  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('journal_entries');
      await txn.delete('goal_milestones');
      await txn.delete('goals');
      await txn.delete('calendar_events');
      await txn.delete('health_logs');
    });
  }
}
