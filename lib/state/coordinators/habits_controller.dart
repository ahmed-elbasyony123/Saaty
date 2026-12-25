import 'dart:async';

import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../services/streak_service.dart';
import '../../widgets/saaty_cutscene_overlay.dart';
import '../app_session_state.dart';
import '../session_hooks.dart';

/// Owns the habit tracker: create, rename, archive, delete, and the one tap
/// that ticks a habit for today (#103).
///
/// It reads and writes through the data store, never through a stored counter:
/// the streak, the XP and the week's progress are all derived from the
/// `habit_checkins` rows, so un-ticking a day removes its XP the same way
/// deleting an entry removes its hour.
class HabitsController {
  HabitsController({
    required this.dependencies,
    required this.state,
    required this.hooks,
  });

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;

  /// The habits the tracker shows, in the user's order, archived ones last.
  List<Habit> get habits =>
      state.habits.where((h) => h.isActive).toList(growable: false);

  List<Habit> get archived => state.habits
      .where((h) => h.isArchived && !h.isDeleted)
      .toList(growable: false);

  /// The current Monday-first week of every active habit.
  List<HabitWeek> weeks({DateTime? now}) => [
        for (final habit in habits)
          buildHabitWeek(
            habit: habit,
            checkins: state.habitCheckins,
            now: now,
          ),
      ];

  /// Whether [habit] is ticked on the day of [now].
  bool isTickedToday(Habit habit, {DateTime? now}) {
    final key = formatDateKey(now ?? DateTime.now());
    return state.habitCheckins
        .any((c) => c.habitId == habit.id && c.date == key && !c.isDeleted);
  }

  Future<Habit> createHabit({
    required String name,
    String? emoji,
    int targetPerWeek = 7,
  }) async {
    final trimmed = name.trim();
    final habit = Habit(
      id: 'h_${DateTime.now().millisecondsSinceEpoch}',
      name: trimmed.isEmpty ? 'عادة جديدة' : trimmed,
      emoji: emoji,
      targetPerWeek: targetPerWeek,
      position: state.habits.length,
    );
    await dependencies.data.upsertHabit(habit);
    await _reload();
    return habit;
  }

  /// Renames a habit, changes its emoji or its weekly target.
  Future<void> updateHabit(
    Habit habit, {
    String? name,
    String? emoji,
    bool clearEmoji = false,
    int? targetPerWeek,
  }) async {
    final trimmed = name?.trim();
    await dependencies.data.upsertHabit(
      habit.copyWith(
        name: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
        emoji: emoji,
        clearEmoji: clearEmoji,
        targetPerWeek: targetPerWeek,
      ),
    );
    await _reload();
  }

  /// Hides the habit from the tracker without deleting its history.
  Future<void> archiveHabit(Habit habit) async {
    await dependencies.data.upsertHabit(
      habit.copyWith(archivedAt: DateTime.now().millisecondsSinceEpoch),
    );
    await _reload();
  }

  Future<void> restoreHabit(Habit habit) async {
    await dependencies.data.upsertHabit(habit.copyWith(clearArchivedAt: true));
    await _reload();
  }

  /// Soft delete: a tombstone, so the delete reaches the other device and the
  /// check-ins can still be restored from a backup.
  Future<void> deleteHabit(Habit habit) async {
    await dependencies.data.deleteHabit(habit.id);
    await _reload();
  }

  /// Ticks [habit] for today, or un-ticks it when it is already ticked.
  ///
  /// Returns whether the habit is ticked after the call. Idempotent per habit
  /// per day: the row id is `<habitId>_<date>` and the table carries a unique
  /// index on `(habit_id, date)`, so a double tap cannot produce two rows.
  Future<bool> toggleToday(Habit habit, {DateTime? now}) async {
    final todayKey = formatDateKey(now ?? DateTime.now());
    final checkinId = HabitCheckin.checkinIdFor(habit.id, todayKey);
    final ticked = state.habitCheckins
        .any((c) => c.id == checkinId && !c.isDeleted);

    if (ticked) {
      await dependencies.data.deleteHabitCheckin(checkinId);
      await _reload();
      return false;
    }

    // The flame is the day's first activity of any kind, so it is decided
    // before the tick is written and only when nothing else happened today.
    final firstActivityToday = !StreakService.hasActivityOn(
      dateKey: todayKey,
      entries: state.entries,
      pomodoroSessions: state.pomodoroSessions,
      habitCheckins: state.habitCheckins,
    );

    await dependencies.data.upsertHabitCheckin(
      HabitCheckin.forDay(habitId: habit.id, date: todayKey),
    );
    await _reload();

    if (firstActivityToday) {
      final ctx = hooks.navigatorContext();
      if (ctx != null) {
        unawaited(
          SaatyCutsceneOverlay.showStreakFlame(
            ctx,
            streakDays: state.streakSummary.currentStreak,
            xpEarned: StreakService.habitCheckinXp,
            accessoryKey: state.settings.mascotAccessory,
          ),
        );
      }
    }
    return true;
  }

  Future<void> _reload() async {
    state.habits = await dependencies.data.getAllHabits();
    state.habitCheckins = await dependencies.data.getAllHabitCheckins();
    hooks.onChanged();
    hooks.scheduleCloudSync();
  }
}
