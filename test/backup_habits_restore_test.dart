import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/backup_service.dart';
import 'package:saaty_journal/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The restore half of #103, against a real SQLite database.
///
/// A payload test proves the backup *writes* habits; this proves a restore
/// *puts them back*, which is the failure that matters — a restore that drops
/// them is silent data loss.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // No skip path: without the FFI library this file fails rather than passing
  // on a line of output (#118).
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    {
      // The database file is created at the current version with the habit
      // tables in place, which is exactly what an upgraded install looks like.
      // Opening a *fresh* file through DatabaseService runs its whole ladder,
      // and the v12 step is not re-runnable (see the report: #98's
      // applyV12Upgrade adds planned_minutes to a table onCreate already made
      // with it), so the fixture is built here instead.
      final dir = await databaseFactoryFfi.getDatabasesPath();
      final path = p.join(dir, 'saaty_v2.db');
      // The path is shared with every other test that opens DatabaseService,
      // so a file left behind by an earlier run would be reused at its old
      // version and onCreate would never build the habit tables.
      await databaseFactoryFfi.deleteDatabase(path);
      final seeded = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: DatabaseService.schemaVersion,
          onCreate: (db, version) => DatabaseService.createHabitTables(db),
        ),
      );
      await seeded.close();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // One database file for the suite: each test starts with no habits. Only
    // the habit tables exist in the fixture, so they are what gets cleared.
    final db = await databaseFactoryFfi.openDatabase(
      p.join(await databaseFactoryFfi.getDatabasesPath(), 'saaty_v2.db'),
    );
    await db.delete('habits');
    await db.delete('habit_checkins');
  });

  test('a restore writes habits and their check-ins back', () async {

    final payload = BackupService.buildBackupPayload(
      settings: AppSettings(),
      entries: const [],
      goals: const [],
      health: const [],
      categories: const [],
      tags: const [],
      quietWindows: const [],
      habits: [
        Habit(
          id: 'h1',
          name: 'رياضة',
          emoji: '🏃',
          targetPerWeek: 3,
          position: 1,
          updatedAt: 700,
        ),
        Habit(
          id: 'h2',
          name: 'قراءة',
          targetPerWeek: 5,
          archivedAt: 800,
          updatedAt: 800,
        ),
      ],
      habitCheckins: [
        HabitCheckin.forDay(
          habitId: 'h1',
          date: '2026-12-24',
          updatedAt: 701,
        ),
        HabitCheckin.forDay(
          habitId: 'h1',
          date: '2026-12-25',
          updatedAt: 702,
        ),
      ],
    );

    final result =
        await BackupService.restoreFromJson(jsonEncode(payload));
    expect(result.ok, isTrue, reason: result.message);

    final habits = await DatabaseService.instance.getAllHabits();
    expect(habits.map((h) => h.id), containsAll(<String>['h1', 'h2']));
    final sport = habits.firstWhere((h) => h.id == 'h1');
    expect(sport.name, 'رياضة');
    expect(sport.emoji, '🏃');
    expect(sport.targetPerWeek, 3);

    // The archived habit comes back archived, not active.
    final reading = habits.firstWhere((h) => h.id == 'h2');
    expect(reading.isArchived, isTrue);

    final checkins = await DatabaseService.instance.getAllHabitCheckins();
    expect(checkins, hasLength(2));
    expect(
      checkins.map((c) => c.id),
      containsAll(<String>['h1_2026-12-24', 'h1_2026-12-25']),
    );
  });

  test('a backup written before habits restores cleanly and writes none',
      () async {

    final legacy = {
      'app': 'saaty',
      'version': '10.0',
      'exportedAt': '2026-12-01T10:00:00.000',
      'secretsExcluded': true,
      'entries': <Map<String, dynamic>>[],
      'goals': <Map<String, dynamic>>[],
    };

    final result = await BackupService.restoreFromJson(jsonEncode(legacy));
    expect(result.ok, isTrue, reason: result.message);

    expect(await DatabaseService.instance.getAllHabits(), isEmpty);
    expect(await DatabaseService.instance.getAllHabitCheckins(), isEmpty);
  });
}
