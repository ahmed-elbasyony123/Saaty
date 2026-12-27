import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/app_models.dart';
import '../platform/app_data_store.dart';
import '../platform/app_dependencies.dart';
import 'app_log.dart';
import 'database_encryption.dart';

class DatabaseService implements AppDataStore {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  /// Deleted rows (tombstones) older than this are removed on app start.
  static const int tombstoneRetentionDays =
      DatabaseServiceTombstoneCutoff.retentionDays;

  static const int _msPerDay = DatabaseServiceTombstoneCutoff.msPerDay;

  /// The schema version this build writes.
  ///
  /// The ladder is append-only and numbers are assigned when a patch is
  /// applied, so the number lives here and in the ladder line below, and
  /// nowhere else. Bump this and both move together.
  ///
  /// v14 is quick add (#104), v15 is the recurrence rule (#102), v16 is the
  /// habit tracker (#103), v17 is passive focus telemetry (#92), and v18 is
  /// cross-device Pomodoro hand-off count.
  static const int schemaVersion = 20;

  /// True when a deleted row is older than the retention window.
  static bool isTombstoneExpired(int? deletedAtMs, int nowMs) {
    if (deletedAtMs == null) return false;
    return nowMs - deletedAtMs > tombstoneRetentionDays * _msPerDay;
  }

  /// Cutoff timestamp for purging tombstones at [nowMs].
  static int tombstoneCutoffMs(int nowMs) =>
      DatabaseServiceTombstoneCutoff.compute(
        DateTime.fromMillisecondsSinceEpoch(nowMs),
      );

  Database? _db;
  Future<Database>? _opening;

  Future<Database> get database {
    final existing = _db;
    if (existing != null) return Future.value(existing);
    return _opening ??= _open().then(
      (db) {
        _db = db;
        return db;
      },
      onError: (Object error, StackTrace stack) {
        _opening = null;
        Error.throwWithStackTrace(error, stack);
      },
    );
  }

  Future<Database> _open() async {
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'saaty_v2.db');
    Future<void> handleCreate(Database db, int version) async {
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
            logged_minutes INTEGER NOT NULL DEFAULT 0,
            deadline TEXT,
            last_worked_date TEXT,
            project TEXT,
            tags_json TEXT,
            updated_at INTEGER NOT NULL DEFAULT 0,
            deleted_at INTEGER,
            review_intervals_json TEXT,
            review_stage INTEGER NOT NULL DEFAULT 0,
            review_started_date TEXT,
            last_reviewed_date TEXT
          )
        ''');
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
            -- The v14 quick-add column. Superseded by recurrence_rule below
            -- when #102 landed; kept so the ladder stays append-only, and
            -- nothing writes or reads it any more.
            recurrence TEXT,
            recurrence_rule TEXT,
            completed_at TEXT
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
            sleep_hours REAL,
            steps INTEGER NOT NULL,
            activity_minutes INTEGER NOT NULL,
            updated_at INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE pomodoro_sessions (
            id TEXT PRIMARY KEY,
            date TEXT NOT NULL,
            started_at INTEGER NOT NULL,
            duration_minutes INTEGER NOT NULL,
            planned_minutes INTEGER,
            -- Passive focus telemetry (#92). Nullable, no DEFAULT: a row
            -- written before v17 reads back null rather than 0.
            pause_count INTEGER,
            total_pause_sec INTEGER,
            away_count INTEGER,
            away_sec INTEGER,
            ended_reason TEXT,
            break_skipped INTEGER,
            local_hour INTEGER,
            day_of_week INTEGER,
            energy_rating INTEGER,
            telemetry_source TEXT,
            suggested_minutes INTEGER,
            longest_focus_sec INTEGER,
            time_to_first_pause_sec INTEGER,
            sessions_today_before INTEGER,
            focus_minutes_today_before INTEGER,
            utc_offset_min INTEGER,
            telemetry_version INTEGER,
            unfocused_sec INTEGER,
            platform TEXT,
            handoff_count INTEGER,
            goal_id TEXT,
            milestone_id TEXT,
            task_text TEXT NOT NULL,
            is_manual INTEGER NOT NULL DEFAULT 0,
            xp_earned INTEGER NOT NULL DEFAULT 0,
            hard_mode INTEGER NOT NULL DEFAULT 0,
            segments_json TEXT,
            -- The v8 and v9 steps add these two on the upgrade path, so a fresh
            -- install has to start with them: getAllPomodoroSessions filters on
            -- deleted_at and deletePomodoroSession writes both (#118).
            updated_at INTEGER,
            deleted_at INTEGER
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_pomo_date ON pomodoro_sessions (date)',
        );
        // A fresh install runs the same steps the upgrade path runs, so the two
        // can never drift apart. Every step has to be safe on a table that
        // already has what it adds, because onCreate has just built the current
        // shape: that is what #118 was, and what the guard in each step and
        // test/fresh_database_open_test.dart now protect.
        await applyV11Upgrade(db);
        await applyV12Upgrade(db);
        await applyV13Upgrade(db);
        await applyQuickAddUpgrade(db);
        await applyV15Upgrade(db);
        await applyHabitsUpgrade(db);
        await applyV17Upgrade(db);
        await applyV18Upgrade(db);
        await applyV19Upgrade(db);
    }

    Future<void> handleUpgrade(Database db, int oldVersion, int newVersion) async {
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
        if (oldVersion < 6) {
          // Calendar event id on entries, and sync columns on goals/health.
          try {
            await db.execute(
              'ALTER TABLE journal_entries ADD COLUMN calendar_event_id TEXT',
            );
          } catch (e, st) {
            logError('dbUpgrade<6-entry', e, st);
          }
          try {
            await db.execute(
              'ALTER TABLE goals ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
            );
          } catch (e, st) {
            logError('dbUpgrade<6-goal-updated', e, st);
          }
          try {
            await db.execute(
              'ALTER TABLE goals ADD COLUMN deleted_at INTEGER',
            );
          } catch (e, st) {
            logError('dbUpgrade<6-goal-deleted', e, st);
          }
          try {
            await db.execute(
              'ALTER TABLE health_logs ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
            );
          } catch (e, st) {
            logError('dbUpgrade<6-health', e, st);
          }
        }
        if (oldVersion < 7) {
          try {
            await db.execute(
              'ALTER TABLE goals ADD COLUMN logged_minutes INTEGER NOT NULL DEFAULT 0',
            );
            await db.execute(
              'UPDATE goals SET logged_minutes = logged_hours * 60 WHERE logged_minutes = 0 AND logged_hours > 0',
            );
          } catch (e, st) {
            logError('dbUpgrade<7-goals-min', e, st);
          }
          try {
            await db.execute(
              'ALTER TABLE goal_milestones ADD COLUMN spent_minutes INTEGER NOT NULL DEFAULT 0',
            );
          } catch (e, st) {
            logError('dbUpgrade<7-ms-min', e, st);
          }
          try {
            await db.execute('''
              CREATE TABLE IF NOT EXISTS pomodoro_sessions (
                id TEXT PRIMARY KEY,
                date TEXT NOT NULL,
                started_at INTEGER NOT NULL,
                duration_minutes INTEGER NOT NULL,
                goal_id TEXT,
                milestone_id TEXT,
                task_text TEXT NOT NULL,
                is_manual INTEGER NOT NULL DEFAULT 0,
                xp_earned INTEGER NOT NULL DEFAULT 0,
                hard_mode INTEGER NOT NULL DEFAULT 0
              )
            ''');
            await db.execute(
              'CREATE INDEX IF NOT EXISTS idx_pomo_date ON pomodoro_sessions (date)',
            );
          } catch (e, st) {
            logError('dbUpgrade<7-pomo', e, st);
          }
        }
        if (oldVersion < 8) {
          // Subtask order inside a goal, and the subtask split of a session.
          try {
            await db.execute(
              'ALTER TABLE goal_milestones ADD COLUMN position INTEGER NOT NULL DEFAULT 0',
            );
            // Older rows only had their insertion order; keep exactly that
            // order so nothing visibly moves on upgrade.
            await db.execute('UPDATE goal_milestones SET position = rowid');
          } catch (e, st) {
            logError('dbUpgrade<8-ms-position', e, st);
          }
          try {
            await db.execute(
              'ALTER TABLE pomodoro_sessions ADD COLUMN segments_json TEXT',
            );
          } catch (e, st) {
            logError('dbUpgrade<8-segments', e, st);
          }
        }
        if (oldVersion < 9) {
          // Cloud sync needs a last-write-wins stamp and a soft delete on
          // Pomodoro sessions, the same pair journal_entries already carries.
          try {
            await db.execute(
              'ALTER TABLE pomodoro_sessions ADD COLUMN updated_at INTEGER',
            );
          } catch (e, st) {
            logError('dbUpgrade<9-updated-at', e, st);
          }
          try {
            await db.execute(
              'UPDATE pomodoro_sessions SET updated_at = started_at '
              'WHERE updated_at IS NULL',
            );
          } catch (e, st) {
            logError('dbUpgrade<9-backfill', e, st);
          }
          try {
            await db.execute(
              'ALTER TABLE pomodoro_sessions ADD COLUMN deleted_at INTEGER',
            );
          } catch (e, st) {
            logError('dbUpgrade<9-deleted-at', e, st);
          }
        }
        if (oldVersion < 10) {
          await applyV10Upgrade(db);
        }
        if (oldVersion < 11) {
          await applyV11Upgrade(db);
        }
        if (oldVersion < 12) {
          await applyV12Upgrade(db);
        }
        if (oldVersion < 13) {
          await applyV13Upgrade(db);
        }
        if (oldVersion < 14) {
          await applyQuickAddUpgrade(db);
        }
        if (oldVersion < 15) {
          await applyV15Upgrade(db);
        }
        if (oldVersion < 16) {
          await applyHabitsUpgrade(db);
        }
        if (oldVersion < 17) {
          await applyV17Upgrade(db);
        }
        if (oldVersion < 18) {
          await applyV18Upgrade(db);
        }
        if (oldVersion < 19) {
          await applyV19Upgrade(db);
        }
        if (oldVersion < 20) {
          await applyV20Upgrade(db);
        }
    }

    final deps = AppDependencies.currentOrNull;
    if (deps != null && deps.capabilities.isAndroid) {
      return openEncryptedAndroidDatabase(
        fullPath: fullPath,
        version: schemaVersion,
        secrets: deps.secrets,
        onCreate: handleCreate,
        onUpgrade: handleUpgrade,
      );
    }
    return openDatabase(
      fullPath,
      // The ladder is append-only. v11 is the countdown table (#101), v12 is
      // the planned length of a session (#98), v13 is subtask priority (#100),
      // v14 is quick add (#104), v15 is the recurrence rule (#102), v16 is the
      // habit tracker (#103), v17 is passive focus telemetry (#92), v18 is
      // cross-device hand-off count, and v19 is goal projects & tags.
      version: schemaVersion,
      onCreate: handleCreate,
      onUpgrade: handleUpgrade,
    );
  }

  /// Schema v10: a mood and sleep hours are optional, and an entry says where
  /// it came from and when the work happened.
  ///
  /// SQLite cannot drop a NOT NULL constraint in place, so both tables are
  /// rebuilt. Kept as a named function taking a [DatabaseExecutor] so a test
  /// can run it against a real SQLite database.
  static Future<void> applyV10Upgrade(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE journal_entries_v10 (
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
      INSERT INTO journal_entries_v10 (
        id, date, hour, text, category, mood, observed_at,
        goal_id, synced_to_calendar, calendar_event_id, updated_at,
        deleted_at
      )
      SELECT
        id, date, hour, text, category, mood, NULL,
        goal_id, synced_to_calendar, calendar_event_id, updated_at,
        deleted_at
      FROM journal_entries
    ''');
    await db.execute('DROP TABLE journal_entries');
    await db.execute(
      'ALTER TABLE journal_entries_v10 RENAME TO journal_entries',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_entries_date_hour '
      'ON journal_entries (date, hour)',
    );

    await db.execute('''
      CREATE TABLE health_logs_v10 (
        date TEXT PRIMARY KEY,
        sleep_hours REAL,
        steps INTEGER NOT NULL,
        activity_minutes INTEGER NOT NULL,
        updated_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      INSERT INTO health_logs_v10 (
        date, sleep_hours, steps, activity_minutes, updated_at
      )
      SELECT date, sleep_hours, steps, activity_minutes, updated_at
      FROM health_logs
    ''');
    await db.execute('DROP TABLE health_logs');
    await db.execute('ALTER TABLE health_logs_v10 RENAME TO health_logs');
  }

  /// Schema v11: the countdown table (#101).
  ///
  /// Additive only: an existing database keeps every row it had, and running
  /// the step twice is a no-op, which is what makes the append-only ladder safe
  /// to re-run. Kept as a named function taking a [DatabaseExecutor] so a test
  /// can run it against a real SQLite database.
  static Future<void> applyV11Upgrade(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS countdowns (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        date TEXT NOT NULL,
        emoji TEXT,
        position INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0,
        deleted_at INTEGER
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_countdowns_date ON countdowns (date)',
    );
  }

  /// Schema v12: a session says how long it was *planned* for, so
  /// `duration_minutes` can mean the time actually spent.
  ///
  /// Nullable and with no default, which is the only form of ADD COLUMN that
  /// leaves existing rows untouched: a row written before v12 reads back NULL,
  /// never 0, so nobody's history claims a planned length it never had (#92
  /// §4). Kept as a named function taking a [DatabaseExecutor], the v10 shape,
  /// so a test can run it against a real SQLite database.
  ///
  /// This is v12, not v11: #101 took v11 with the countdowns table, and the
  /// ladder is append-only, so this step moved up one. #92 takes v14 when it is
  /// built.
  static Future<void> applyV12Upgrade(DatabaseExecutor db) async {
    // The guard is load-bearing, not defensive: onCreate builds the table with
    // this column and then calls this step, so without the check a fresh
    // install dies with `duplicate column name: planned_minutes` before it can
    // open at all (#118). v13 and the quick-add step already work this way.
    final columns = await db.rawQuery('PRAGMA table_info(pomodoro_sessions)');
    if (columns.any((c) => c['name'] == 'planned_minutes')) return;
    await db.execute(
      'ALTER TABLE pomodoro_sessions ADD COLUMN planned_minutes INTEGER',
    );
  }

  /// Schema v13: a subtask can carry a P1–P4 priority (#100).
  ///
  /// The column is nullable and has no DEFAULT: null means «بدون أولوية», and
  /// a default would rank every subtask that already exists as something
  /// nobody chose. Running it twice is a no-op, so a half-applied upgrade can
  /// be retried instead of leaving the table without the column.
  ///
  /// This is v13, not v12: the patch was written against v12, which #98 took
  /// for `planned_minutes`. #92 takes v14.
  /// Schema v14: a subtask can repeat, and knows when it last closed (#102).
  ///
  /// Both columns are nullable and have no DEFAULT. Null means «مش متكررة» and
  /// «عمرها ما اتقفلت», and a default would make every subtask that already
  /// exists repeat daily the moment it was ticked. The step is guarded by a
  /// PRAGMA, so running it twice is a no-op and a half-applied upgrade can be
  /// retried.
  ///
  /// This is v15, not the v14 the patch was written against: #104 took v14
  /// with the quick-add columns. #92 takes v17.
  static Future<void> applyV15Upgrade(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(goal_milestones)');
    final names = columns.map((c) => c['name']).toSet();
    if (!names.contains('recurrence_rule')) {
      await db.execute(
        'ALTER TABLE goal_milestones ADD COLUMN recurrence_rule TEXT',
      );
    }
    if (!names.contains('completed_at')) {
      await db.execute(
        'ALTER TABLE goal_milestones ADD COLUMN completed_at TEXT',
      );
    }
  }

  /// Schema v17: passive focus telemetry on `pomodoro_sessions` (#92).
  ///
  /// Nineteen columns, every one nullable with no DEFAULT. That is the only
  /// form of ADD COLUMN that leaves existing rows alone, and here it is the
  /// whole point: a row written before this step reads back null on every
  /// signal, because nothing measured it. A DEFAULT 0 would manufacture a
  /// measurement nobody took, and a dataset full of invented zeros is worse
  /// than no dataset.
  ///
  /// The one backfill writes a provenance marker rather than a value: the rows
  /// that already exist were not observed under this definition, so they are
  /// `legacy` (or `manual`, which the existing `is_manual` column already
  /// says). That is also why no `local_hour` is backfilled: the `started_at`
  /// those rows carry was reconstructed at write time and is late by any paused
  /// time, so an hour computed from it would look like a measurement and be
  /// wrong.
  ///
  /// Guarded column by column with a PRAGMA, like every step since v13, because
  /// onCreate runs this after it has just built the current shape (#118).
  static Future<void> applyV17Upgrade(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(pomodoro_sessions)');
    final present = columns.map((c) => c['name']).toSet();
    const added = <String, String>{
      'pause_count': 'INTEGER',
      'total_pause_sec': 'INTEGER',
      'away_count': 'INTEGER',
      'away_sec': 'INTEGER',
      'ended_reason': 'TEXT',
      'break_skipped': 'INTEGER',
      'local_hour': 'INTEGER',
      'day_of_week': 'INTEGER',
      'energy_rating': 'INTEGER',
      'telemetry_source': 'TEXT',
      'suggested_minutes': 'INTEGER',
      'longest_focus_sec': 'INTEGER',
      'time_to_first_pause_sec': 'INTEGER',
      'sessions_today_before': 'INTEGER',
      'focus_minutes_today_before': 'INTEGER',
      'utc_offset_min': 'INTEGER',
      'telemetry_version': 'INTEGER',
      'unfocused_sec': 'INTEGER',
      'platform': 'TEXT',
    };
    for (final entry in added.entries) {
      if (present.contains(entry.key)) continue;
      await db.execute(
        'ALTER TABLE pomodoro_sessions ADD COLUMN ${entry.key} ${entry.value}',
      );
    }
    // A provenance marker, not a measurement, and only where there is none:
    // running the step twice changes nothing.
    await db.rawUpdate(
      'UPDATE pomodoro_sessions SET telemetry_source = '
      "CASE WHEN is_manual = 1 THEN 'manual' ELSE 'legacy' END "
      'WHERE telemetry_source IS NULL',
    );
  }

  /// Schema v18: cross-device Pomodoro hand-off count on `pomodoro_sessions`.
  ///
  /// Nullable with no DEFAULT so pre-v18 rows read back null rather than 0.
  /// Guarded with PRAGMA table_info so running the step twice (or after
  /// onCreate) is a safe no-op.
  static Future<void> applyV18Upgrade(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(pomodoro_sessions)');
    final present = columns.map((c) => c['name']).toSet();
    if (!present.contains('handoff_count')) {
      await db.execute(
        'ALTER TABLE pomodoro_sessions ADD COLUMN handoff_count INTEGER',
      );
    }
  }

  /// Schema v19: optional project grouping and free-form tags on `goals`.
  /// Spaced repetition for goals (#175): the gaps, the stage, and the two
  /// days. Added with defaults so every existing goal reads as "not
  /// scheduled" rather than as due today.
  static Future<void> applyV20Upgrade(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(goals)');
    final present = columns.map((c) => c['name']).toSet();
    if (!present.contains('review_intervals_json')) {
      await db.execute('ALTER TABLE goals ADD COLUMN review_intervals_json TEXT');
    }
    if (!present.contains('review_stage')) {
      await db.execute(
        'ALTER TABLE goals ADD COLUMN review_stage INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (!present.contains('review_started_date')) {
      await db.execute('ALTER TABLE goals ADD COLUMN review_started_date TEXT');
    }
    if (!present.contains('last_reviewed_date')) {
      await db.execute('ALTER TABLE goals ADD COLUMN last_reviewed_date TEXT');
    }
  }

  static Future<void> applyV19Upgrade(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(goals)');
    final present = columns.map((c) => c['name']).toSet();
    if (!present.contains('project')) {
      await db.execute('ALTER TABLE goals ADD COLUMN project TEXT');
    }
    if (!present.contains('tags_json')) {
      await db.execute('ALTER TABLE goals ADD COLUMN tags_json TEXT');
    }
  }

  static Future<void> applyV13Upgrade(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(goal_milestones)');
    final alreadyThere = columns.any((c) => c['name'] == 'priority');
    if (alreadyThere) return;
    await db.execute(
      'ALTER TABLE goal_milestones ADD COLUMN priority INTEGER',
    );
  }

  /// The quick-add step (#104): a subtask can carry the day, the time and the
  /// rule a quick-added line produced.
  ///
  /// All three columns are nullable and carry no DEFAULT, the only form of ADD
  /// COLUMN that leaves existing rows alone: a subtask written before this
  /// step reads back with no date, no time and no rule, which is exactly what
  /// it had. Running the step twice is a no-op, so a half-applied upgrade can
  /// be retried.
  static Future<void> applyQuickAddUpgrade(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(goal_milestones)');
    final present = columns.map((c) => c['name']).toSet();
    if (!present.contains('due_date')) {
      await db.execute('ALTER TABLE goal_milestones ADD COLUMN due_date TEXT');
    }
    if (!present.contains('due_time')) {
      await db.execute('ALTER TABLE goal_milestones ADD COLUMN due_time TEXT');
    }
    if (!present.contains('recurrence')) {
      await db.execute(
        'ALTER TABLE goal_milestones ADD COLUMN recurrence TEXT',
      );
    }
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

  Future<void> _softDelete(String table, String id) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.update(
      table,
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> upsertEntry(JournalEntry entry) async {
    final db = await database;
    await db.transaction((txn) async {
      if (entry.deletedAt == null) {
        // Soft-delete slot collisions so the displaced row becomes a tombstone
        // that propagates to Supabase instead of resurrecting on future syncs.
        final now = entry.updatedAt;
        await txn.update(
          'journal_entries',
          {'text': '', 'deleted_at': now, 'updated_at': now},
          where: '(date = ? AND hour = ?) AND id != ? AND deleted_at IS NULL',
          whereArgs: [entry.date, entry.hour, entry.id],
        );
      }
      await txn.insert(
        'journal_entries',
        entry.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  /// Soft delete. The row stays as a tombstone so other devices get the delete.
  Future<void> deleteEntry(String id) => _softDelete('journal_entries', id);

  Future<List<Goal>> _goalsWhere({required bool includeDeleted}) async {
    final db = await database;
    final goalRows = await db.query(
      'goals',
      where: includeDeleted ? null : 'deleted_at IS NULL',
    );
    final msRows = await db.query(
      'goal_milestones',
      orderBy: 'position ASC, rowid ASC',
    );
    final msByGoal = <String, List<GoalMilestone>>{};
    for (final row in msRows) {
      final ms = GoalMilestone.fromDbMap(row);
      msByGoal.putIfAbsent(ms.goalId, () => []).add(ms);
    }
    return goalRows
        .map((r) => Goal.fromDbMap(r, milestones: msByGoal[r['id']] ?? []))
        .toList();
  }

  Future<List<Goal>> getAllGoals() => _goalsWhere(includeDeleted: false);

  /// All goals, including soft-deleted ones. Used by cloud sync.
  Future<List<Goal>> getAllGoalsForSync() => _goalsWhere(includeDeleted: true);

  Future<void> upsertGoal(Goal goal) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'goals',
        goal.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete('goal_milestones', where: 'goal_id = ?', whereArgs: [goal.id]);
      // The list order is the order the user sees, so it is what gets stored:
      // dragging a subtask rewrites these positions.
      var position = 0;
      for (final ms in goal.milestones) {
        await txn.insert(
          'goal_milestones',
          {...ms.toDbMap(), 'position': position++},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  /// Soft delete. The row stays as a tombstone so other devices get the delete.
  Future<void> deleteGoal(String goalId) => _softDelete('goals', goalId);

  /// Hard delete of tombstones older than [tombstoneRetentionDays].
  /// Returns the number of removed journal entries and goals.
  Future<int> purgeOldTombstones({DateTime? now}) async {
    final db = await database;
    final cutoff = tombstoneCutoffMs(
      (now ?? DateTime.now()).millisecondsSinceEpoch,
    );
    var removed = 0;
    await db.transaction((txn) async {
      for (final table in const [
        'journal_entries',
        'pomodoro_sessions',
        'countdowns',
        'habit_checkins',
        'habits',
      ]) {
        removed += await txn.delete(
          table,
          where: 'deleted_at IS NOT NULL AND deleted_at < ?',
          whereArgs: [cutoff],
        );
      }
      final oldGoalIds = await txn.query(
        'goals',
        columns: ['id'],
        where: 'deleted_at IS NOT NULL AND deleted_at < ?',
        whereArgs: [cutoff],
      );
      for (final row in oldGoalIds) {
        final id = row['id'] as String;
        await txn.delete('goal_milestones', where: 'goal_id = ?', whereArgs: [id]);
      }
      removed += await txn.delete(
        'goals',
        where: 'deleted_at IS NOT NULL AND deleted_at < ?',
        whereArgs: [cutoff],
      );
    });
    return removed;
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
      await txn.delete('pomodoro_sessions');
      await txn.delete('countdowns');
      await txn.delete('habit_checkins');
      await txn.delete('habits');
    });
  }

  Future<List<PomodoroSession>> getAllPomodoroSessions() async {
    final db = await database;
    final rows = await db.query(
      'pomodoro_sessions',
      where: 'deleted_at IS NULL',
      orderBy: 'started_at DESC',
    );
    return rows.map(PomodoroSession.fromDbMap).toList();
  }

  /// All sessions, including tombstones. Used by cloud sync.
  Future<List<PomodoroSession>> getAllPomodoroSessionsForSync() async {
    final db = await database;
    final rows = await db.query('pomodoro_sessions');
    return rows.map(PomodoroSession.fromDbMap).toList();
  }

  Future<void> insertPomodoroSession(PomodoroSession session) async {
    final db = await database;
    await db.insert(
      'pomodoro_sessions',
      session.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Soft-deletes a session: the row stays as a tombstone so the deletion can
  /// travel to other devices before [purgeOldTombstones] removes it.
  Future<void> deletePomodoroSession(String id) =>
      _softDelete('pomodoro_sessions', id);

  /// Schema v15 (number to be assigned by the shipper): the habit tracker
  /// (#103).
  ///
  /// Additive only, and `IF NOT EXISTS` throughout, so re-running the step is a
  /// no-op. `habit_checkins` carries a unique index on `(habit_id, date)`: one
  /// habit cannot be ticked twice on one day, and the database is the
  /// enforcement rather than the UI.
  static Future<void> createHabitTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS habits (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        emoji TEXT,
        target_per_week INTEGER NOT NULL DEFAULT 7,
        position INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0,
        archived_at INTEGER,
        deleted_at INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS habit_checkins (
        id TEXT PRIMARY KEY,
        habit_id TEXT NOT NULL,
        date TEXT NOT NULL,
        updated_at INTEGER NOT NULL DEFAULT 0,
        deleted_at INTEGER
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_habit_checkins_day '
      'ON habit_checkins (habit_id, date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_habit_checkins_date '
      'ON habit_checkins (date)',
    );
  }

  /// The ladder step that adds the habit tables to a database that predates
  /// them.
  static Future<void> applyHabitsUpgrade(DatabaseExecutor db) =>
      createHabitTables(db);

  /// The habits the tracker shows: active first, then archived, in the order
  /// the user set. Tombstones are dropped.
  Future<List<Habit>> getAllHabits() async {
    final db = await database;
    final rows = await db.query(
      'habits',
      where: 'deleted_at IS NULL',
      orderBy: 'archived_at IS NOT NULL ASC, position ASC, created_at ASC',
    );
    return rows.map(Habit.fromDbMap).toList();
  }

  /// All habits, tombstones included. Used by cloud sync and backup.
  Future<List<Habit>> getAllHabitsForSync() async {
    final db = await database;
    final rows = await db.query('habits');
    return rows.map(Habit.fromDbMap).toList();
  }

  Future<void> upsertHabit(Habit habit) async {
    final db = await database;
    await db.insert(
      'habits',
      habit.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Soft delete. The row stays as a tombstone so other devices get the delete.
  Future<void> deleteHabit(String habitId) => _softDelete('habits', habitId);

  /// The check-ins this device holds: live rows only, unless [includeDeleted].
  Future<List<HabitCheckin>> getAllHabitCheckins({
    bool includeDeleted = false,
  }) async {
    final db = await database;
    final rows = await db.query(
      'habit_checkins',
      where: includeDeleted ? null : 'deleted_at IS NULL',
    );
    return rows.map(HabitCheckin.fromDbMap).toList();
  }

  /// Writes a tick. The unique `(habit_id, date)` index means a second tick of
  /// the same day replaces the row instead of adding one.
  Future<void> upsertHabitCheckin(HabitCheckin checkin) async {
    final db = await database;
    await db.insert(
      'habit_checkins',
      checkin.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Un-ticks a day: a tombstone, so the removal reaches the other device.
  Future<void> deleteHabitCheckin(String id) =>
      _softDelete('habit_checkins', id);

  /// The countdowns the user sees: nearest date first, tombstones dropped.
  Future<List<Countdown>> getAllCountdowns() async {
    final db = await database;
    final rows = await db.query(
      'countdowns',
      where: 'deleted_at IS NULL',
      orderBy: 'date ASC, position ASC',
    );
    return rows.map(Countdown.fromDbMap).toList();
  }

  /// All countdowns, including tombstones. Used by cloud sync.
  Future<List<Countdown>> getAllCountdownsForSync() async {
    final db = await database;
    final rows = await db.query('countdowns');
    return rows.map(Countdown.fromDbMap).toList();
  }

  Future<void> upsertCountdown(Countdown countdown) async {
    final db = await database;
    await db.insert(
      'countdowns',
      countdown.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Soft delete. The row stays as a tombstone so other devices get the delete.
  Future<void> deleteCountdown(String id) => _softDelete('countdowns', id);
}
