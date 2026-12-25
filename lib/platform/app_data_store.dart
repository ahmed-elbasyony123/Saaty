import '../models/app_models.dart';

/// Persistence seam for the app's local rows.
///
/// [DatabaseService] is the production implementation (SQLite); the
/// in-memory implementation below backs tests. Coordinators receive one of
/// these through `AppDependencies` so no coordinator reaches for the
/// `DatabaseService.instance` singleton.
abstract class AppDataStore {
  Future<int> purgeOldTombstones({DateTime? now});

  Future<List<JournalEntry>> getAllEntries();
  Future<void> upsertEntry(JournalEntry entry);
  Future<void> deleteEntry(String id);

  Future<List<Goal>> getAllGoals();
  Future<void> upsertGoal(Goal goal);
  Future<void> deleteGoal(String goalId);

  Future<List<CalendarEventItem>> getCalendarEventsForDate(String dateKey);
  Future<void> replaceCalendarEventsForDate(
    String dateKey,
    List<CalendarEventItem> events,
  );

  Future<List<HealthLog>> getAllHealthLogs();
  Future<void> upsertHealthLog(HealthLog log);

  Future<List<PomodoroSession>> getAllPomodoroSessions();
  Future<void> insertPomodoroSession(PomodoroSession session);
  Future<void> deletePomodoroSession(String id);

  Future<List<Countdown>> getAllCountdowns();
  Future<void> upsertCountdown(Countdown countdown);
  Future<void> deleteCountdown(String id);

  // Habits (#103).
  Future<List<Habit>> getAllHabits();
  Future<void> upsertHabit(Habit habit);
  Future<void> deleteHabit(String habitId);
  Future<List<HabitCheckin>> getAllHabitCheckins({bool includeDeleted});
  Future<void> upsertHabitCheckin(HabitCheckin checkin);
  Future<void> deleteHabitCheckin(String id);

  Future<void> clearAllData();
}

/// Pure-Dart [AppDataStore] for tests.
///
/// It mirrors the semantics that callers rely on: entries are unique per
/// (date, hour), deletes are tombstones, and reads come back newest-first.
class InMemoryAppDataStore implements AppDataStore {
  final Map<String, JournalEntry> _entries = {};
  final Map<String, Goal> _goals = {};
  final Map<String, List<CalendarEventItem>> _calendar = {};
  final Map<String, HealthLog> _healthLogs = {}; // keyed by date
  final Map<String, PomodoroSession> _sessions = {};
  final Map<String, Countdown> _countdowns = {};
  final Map<String, Habit> _habits = {};
  final Map<String, HabitCheckin> _habitCheckins = {};

  @override
  Future<int> purgeOldTombstones({DateTime? now}) async {
    final cutoff = DatabaseServiceTombstoneCutoff.compute(now);
    final before = _entries.length + _goals.length;
    _entries.removeWhere(
      (_, e) => e.deletedAt != null && e.deletedAt! < cutoff,
    );
    _goals.removeWhere((_, g) => g.deletedAt != null && g.deletedAt! < cutoff);
    return before - (_entries.length + _goals.length);
  }

  @override
  Future<List<JournalEntry>> getAllEntries() async {
    final rows = _entries.values.where((e) => !e.isDeleted).toList()
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate != 0 ? byDate : b.hour.compareTo(a.hour);
      });
    return rows;
  }

  @override
  Future<void> upsertEntry(JournalEntry entry) async {
    if (entry.deletedAt == null) {
      _entries.removeWhere(
        (id, e) =>
            id != entry.id &&
            e.date == entry.date &&
            e.hour == entry.hour &&
            !e.isDeleted,
      );
    }
    _entries[entry.id] = entry;
  }

  @override
  Future<void> deleteEntry(String id) async {
    final existing = _entries[id];
    if (existing == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _entries[id] = existing.copyWith(deletedAt: now, updatedAt: now);
  }

  @override
  Future<List<Goal>> getAllGoals() async =>
      _goals.values.where((g) => !g.isDeleted).toList();

  @override
  Future<void> upsertGoal(Goal goal) async {
    _goals[goal.id] = goal;
  }

  @override
  Future<void> deleteGoal(String goalId) async {
    final existing = _goals[goalId];
    if (existing == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _goals[goalId] = existing.copyWith(deletedAt: now, updatedAt: now);
  }

  @override
  Future<List<CalendarEventItem>> getCalendarEventsForDate(
    String dateKey,
  ) async {
    final rows = [...?_calendar[dateKey]]
      ..sort((a, b) => a.startHour.compareTo(b.startHour));
    return rows;
  }

  @override
  Future<void> replaceCalendarEventsForDate(
    String dateKey,
    List<CalendarEventItem> events,
  ) async {
    _calendar[dateKey] = [...events];
  }

  @override
  Future<List<HealthLog>> getAllHealthLogs() async {
    final rows = _healthLogs.values.toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return rows;
  }

  @override
  Future<void> upsertHealthLog(HealthLog log) async {
    _healthLogs[log.date] = log;
  }

  @override
  Future<List<PomodoroSession>> getAllPomodoroSessions() async {
    final rows = _sessions.values.toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return rows;
  }

  @override
  Future<void> insertPomodoroSession(PomodoroSession session) async {
    _sessions[session.id] = session;
  }

  @override
  Future<void> deletePomodoroSession(String id) async {
    _sessions.remove(id);
  }

  @override
  Future<List<Countdown>> getAllCountdowns() async {
    final rows = _countdowns.values.where((c) => !c.isDeleted).toList()
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.position.compareTo(b.position);
      });
    return rows;
  }

  @override
  Future<void> upsertCountdown(Countdown countdown) async {
    _countdowns[countdown.id] = countdown;
  }

  @override
  Future<void> deleteCountdown(String id) async {
    final existing = _countdowns[id];
    if (existing == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _countdowns[id] = existing.copyWith(deletedAt: now, updatedAt: now);
  }

  @override
  Future<List<Habit>> getAllHabits() async {
    final rows = _habits.values.where((h) => !h.isDeleted).toList()
      ..sort((a, b) {
        final byArchive = (a.isArchived ? 1 : 0).compareTo(b.isArchived ? 1 : 0);
        return byArchive != 0 ? byArchive : a.position.compareTo(b.position);
      });
    return rows;
  }

  @override
  Future<void> upsertHabit(Habit habit) async {
    _habits[habit.id] = habit;
  }

  @override
  Future<void> deleteHabit(String habitId) async {
    final existing = _habits[habitId];
    if (existing == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _habits[habitId] = existing.copyWith(deletedAt: now, updatedAt: now);
  }

  @override
  Future<List<HabitCheckin>> getAllHabitCheckins({
    bool includeDeleted = false,
  }) async {
    return _habitCheckins.values
        .where((c) => includeDeleted || !c.isDeleted)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  Future<void> upsertHabitCheckin(HabitCheckin checkin) async {
    _habitCheckins[checkin.id] = checkin;
  }

  @override
  Future<void> deleteHabitCheckin(String id) async {
    final existing = _habitCheckins[id];
    if (existing == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _habitCheckins[id] = existing.copyWith(deletedAt: now, updatedAt: now);
  }

  @override
  Future<void> clearAllData() async {
    _entries.clear();
    _goals.clear();
    _calendar.clear();
    _healthLogs.clear();
    _sessions.clear();
    _countdowns.clear();
    _habits.clear();
    _habitCheckins.clear();
  }
}

/// Tombstone cutoff shared with `DatabaseService` without importing it.
class DatabaseServiceTombstoneCutoff {
  const DatabaseServiceTombstoneCutoff._();

  static const int retentionDays = 30;
  static const int msPerDay = 24 * 60 * 60 * 1000;

  static int compute(DateTime? now) =>
      (now ?? DateTime.now()).millisecondsSinceEpoch -
      retentionDays * msPerDay;
}
