import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/app_models.dart';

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
      version: 3,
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
            updated_at INTEGER NOT NULL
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
        await _seedInitialData(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          try {
            await db.execute('ALTER TABLE goals ADD COLUMN last_worked_date TEXT');
          } catch (_) {}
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
          } catch (_) {}
        }
      },
    );
    return _db!;
  }

  Future<void> _seedInitialData(Database db) async {
    final now = DateTime.now();
    final today = formatDateKey(now);
    final yesterday = formatDateKey(now.subtract(const Duration(days: 1)));
    final twoDaysAgo = formatDateKey(now.subtract(const Duration(days: 2)));
    final fourDaysAgo = formatDateKey(now.subtract(const Duration(days: 4)));
    final deadline = formatDateKey(now.add(const Duration(days: 14)));
    final nowH = now.hour;
    final h1 = (nowH - 2).clamp(8, 21);
    final h2 = (nowH - 1).clamp(8, 22);

    await db.insert('goals', {
      'id': 'g1',
      'title': 'إطلاق النسخة الأولى من مشروعي الشخصي',
      'category': 'عمل',
      'target_hours': 20,
      'logged_hours': 8,
      'deadline': deadline,
      'last_worked_date': today,
    });
    await db.insert('goal_milestones', {
      'id': 'm1',
      'goal_id': 'g1',
      'text': 'تحديد الميزات الأساسية وتصميم الواجهة',
      'done': 1,
    });
    await db.insert('goal_milestones', {
      'id': 'm2',
      'goal_id': 'g1',
      'text': 'إضافة التحليلات ونظام السلاسل',
      'done': 0,
    });

    await db.insert('goals', {
      'id': 'g2',
      'title': 'قراءة كتاب العادات الذرية وتلخيصه',
      'category': 'دراسة',
      'target_hours': 10,
      'logged_hours': 4,
      'deadline': deadline,
      'last_worked_date': fourDaysAgo,
    });
    await db.insert('goal_milestones', {
      'id': 'm3',
      'goal_id': 'g2',
      'text': 'قراءة النصف الأول',
      'done': 1,
    });
    await db.insert('goal_milestones', {
      'id': 'm4',
      'goal_id': 'g2',
      'text': 'تدوين أهم القواعد العملية',
      'done': 0,
    });

    final seedEntries = [
      {
        'id': 'e_seed_1',
        'date': today,
        'hour': h1,
        'text': 'تخطيط أولويات اليوم ومراجعة جدول المهام الأساسية.',
        'category': 'عمل',
        'mood': '🔥',
        'goal_id': 'g1',
      },
      if (h2 != h1)
        {
          'id': 'e_seed_2',
          'date': today,
          'hour': h2,
          'text': 'جلسة تركيز عميق على تطوير التطبيق.',
          'category': 'عمل',
          'mood': '🔥',
          'goal_id': 'g1',
        },
      {
        'id': 'e_seed_3',
        'date': yesterday,
        'hour': 10,
        'text': 'جلسة برمجة صباحية بدون تشتت.',
        'category': 'عمل',
        'mood': '🔥',
        'goal_id': 'g1',
      },
      {
        'id': 'e_seed_4',
        'date': yesterday,
        'hour': 15,
        'text': 'قراءة 20 صفحة ومراجعة الملاحظات.',
        'category': 'دراسة',
        'mood': '😊',
        'goal_id': 'g2',
      },
      {
        'id': 'e_seed_5',
        'date': twoDaysAgo,
        'hour': 11,
        'text': 'مراجعة خطة المشروع الأسبوعية ومشي 30 دقيقة.',
        'category': 'صحة',
        'mood': '😊',
        'goal_id': null,
      },
    ];

    await db.insert('health_logs', {
      'date': today,
      'sleep_hours': 7.5,
      'steps': 6400,
      'activity_minutes': 35,
    });
    await db.insert('health_logs', {
      'date': yesterday,
      'sleep_hours': 6.0,
      'steps': 4200,
      'activity_minutes': 20,
    });
    await db.insert('health_logs', {
      'date': twoDaysAgo,
      'sleep_hours': 8.0,
      'steps': 8100,
      'activity_minutes': 45,
    });

    for (final e in seedEntries) {
      await db.insert('journal_entries', {
        ...e,
        'synced_to_calendar': 0,
        'updated_at': now.millisecondsSinceEpoch,
      });
    }
  }

  Future<List<JournalEntry>> getAllEntries() async {
    final db = await database;
    final rows = await db.query('journal_entries', orderBy: 'date DESC, hour DESC');
    return rows.map(JournalEntry.fromDbMap).toList();
  }

  Future<List<JournalEntry>> searchEntries(String query) async {
    final db = await database;
    final q = '%${query.trim()}%';
    final rows = await db.query(
      'journal_entries',
      where: 'text LIKE ? OR category LIKE ?',
      whereArgs: [q, q],
      orderBy: 'date DESC, hour DESC',
    );
    return rows.map(JournalEntry.fromDbMap).toList();
  }

  Future<void> upsertEntry(JournalEntry entry) async {
    final db = await database;
    await db.delete(
      'journal_entries',
      where: '(date = ? AND hour = ?) AND id != ?',
      whereArgs: [entry.date, entry.hour, entry.id],
    );
    await db.insert(
      'journal_entries',
      entry.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteEntry(String id) async {
    final db = await database;
    await db.delete('journal_entries', where: 'id = ?', whereArgs: [id]);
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
}
