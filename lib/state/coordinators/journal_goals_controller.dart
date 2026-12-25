import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../services/app_log.dart';
import '../../widgets/adaptive_modal.dart';
import '../../services/daily_quest_service.dart';
import '../../services/streak_service.dart';
import '../../widgets/checkin_sheet.dart';
import '../../widgets/saaty_cutscene_overlay.dart';
import '../app_session_state.dart';
import '../session_hooks.dart';

/// Owns journal entries, goals, milestones, health logs, streak repair and the
/// current task/goal/subtask selection.
class JournalGoalsController {
  JournalGoalsController({
    required this.dependencies,
    required this.state,
    required this.hooks,
  });

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;

  /// Saves the streak freezes that the last compute used to cover missed
  /// days. Called after state.entries change and on startup.
  Future<void> consumeStreakFreezes() async {
    final used = state.streakSummary.freezesUsed;
    if (used <= 0) return;
    final left = (state.settings.streakFreezes - used).clamp(0, 9999);
    state.settings = state.settings.copyWith(streakFreezes: left);
    await dependencies.settings.saveSettings(state.settings);
  }

  bool get canRepairStreakThisMonth => StreakService.canRepairStreak(
        entries: state.entries,
        pomodoroSessions: state.pomodoroSessions,
        lastRepairMonth: state.lastStreakRepairMonth,
      );

  List<DailyQuest> get todayDailyQuests => DailyQuestService.buildTodayQuests(
        entries: state.entries,
        pomodoroSessions: state.pomodoroSessions,
        claimedIds: state.claimedDailyQuestIds,
        startHour: state.settings.startHour,
        endHour: state.settings.endHour,
        checkinIntervalHours: state.settings.checkinIntervalHours,
      );

  String get currentSubtaskLabel {
    if (state.currentGoalId == null || state.currentMilestoneId == null) return '';
    for (final g in state.goals) {
      if (g.id == state.currentGoalId) {
        for (final m in g.milestones) {
          if (m.id == state.currentMilestoneId) return m.text;
        }
      }
    }
    return '';
  }

  Future<void> reloadFromDatabase() async {
    state.entries = await dependencies.data.getAllEntries();
    state.goals = await dependencies.data.getAllGoals();
    state.healthLogs = await dependencies.data.getAllHealthLogs();
    state.pomodoroSessions = await dependencies.data.getAllPomodoroSessions();
    state.countdowns = await dependencies.data.getAllCountdowns();
    state.claimedDailyQuestIds = await DailyQuestService.loadClaimedToday();
    hooks.onChanged();
    unawaited(hooks.refreshWidgets());
  }


  // ---------- Journal state.entries ----------

  Future<void> saveEntry(
    JournalEntry saved, {
    bool celebrateIfFirstToday = true,
  }) async {
    final todayKey = formatDateKey(DateTime.now());
    final hadEntryTodayBefore = state.entries.any((e) => e.date == todayKey);

    var entryToStore = saved;
    if (state.settings.autoPushToCalendar &&
        dependencies.calendar.isSignedIn &&
        !saved.syncedToCalendar) {
      try {
        final pushed = await dependencies.calendar.syncEntryToCalendar(saved);
        // Only a real write to Google Calendar marks the entry synced; the
        // browser template fallback leaves it untouched.
        if (pushed.synced) {
          entryToStore = saved.copyWith(
            syncedToCalendar: true,
            calendarEventId: pushed.eventId,
          );
        }
      } catch (e, st) {
        logError('pushEntryToCalendar', e, st);
      }
    }

    await dependencies.data.upsertEntry(entryToStore);

    // Only apply the change in goal hours: a new link adds one hour, a
    // removed link takes one hour, and editing the text adds nothing.
    JournalEntry? previous;
    for (final e in state.entries) {
      if (e.id == entryToStore.id) {
        previous = e;
        break;
      }
    }
    final oldGoalId = previous?.goalId;
    final newGoalId = entryToStore.goalId;
    if (oldGoalId != newGoalId) {
      if (oldGoalId != null) await _adjustGoalHours(oldGoalId, -1);
      if (newGoalId != null) {
        await _adjustGoalHours(newGoalId, 1, touchDate: todayKey);
      }
    }

    state.entries = await dependencies.data.getAllEntries();
    state.goals = await dependencies.data.getAllGoals();
    await consumeStreakFreezes();
    try {
      await hooks.refreshWidgets();
    } catch (e, st) {
      logError('updateWidget', e, st);
    }
    hooks.onChanged();
    hooks.scheduleCloudSync();
    unawaited(hooks.syncStreakRiskReminder());
    unawaited(hooks.syncGoalDeadlineReminders());

    // Celebrate the first logged hour of the day.
    if (celebrateIfFirstToday &&
        !hadEntryTodayBefore &&
        entryToStore.date == todayKey) {
      final summary = StreakService.compute(
        entries: state.entries,
        goals: state.goals,
        totalPomodoros: state.settings.totalPomodoros,
        bonusXp: state.settings.bonusXp,
        streakFreezes: state.settings.streakFreezes,
        pomodoroSessions: state.pomodoroSessions,
      );
      final ctx = hooks.navigatorContext();
      if (ctx != null) {
        SaatyCutsceneOverlay.showStreakFlame(
          ctx,
          streakDays: summary.currentStreak,
          xpEarned: 15,
          accessoryKey: state.settings.mascotAccessory,
        );
      }
    }
  }

  /// Adds [delta] hours to a goal. Never drops below zero.
  Future<void> _adjustGoalHours(
    String goalId,
    int delta, {
    String? touchDate,
  }) async {
    final idx = state.goals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final oldMin = state.goals[idx].totalLoggedMinutes;
    final newMin = (oldMin + delta * 60).clamp(0, 6000000);
    final newHours = newMin ~/ 60;
    final target = state.goals[idx].targetHours;
    final justCompleted = target > 0 &&
        oldMin < target * 60 &&
        newMin >= target * 60;
    await dependencies.data.upsertGoal(
      state.goals[idx].copyWith(
        loggedMinutes: newMin,
        loggedHours: newHours,
        lastWorkedDate: touchDate ?? state.goals[idx].lastWorkedDate,
      ),
    );
    if (justCompleted) dependencies.haptics.success();
  }

  Future<void> deleteEntry(String id) async {
    JournalEntry? removed;
    for (final e in state.entries) {
      if (e.id == id) {
        removed = e;
        break;
      }
    }
    await dependencies.data.deleteEntry(id);
    if (removed?.goalId != null) {
      await _adjustGoalHours(removed!.goalId!, -1);
    }
    state.entries = await dependencies.data.getAllEntries();
    state.goals = await dependencies.data.getAllGoals();
    try {
      await hooks.refreshWidgets();
    } catch (e, st) {
      logError('updateWidget', e, st);
    }
    await consumeStreakFreezes();
    hooks.onChanged();
    hooks.scheduleCloudSync();

    final deleted = removed;
    hooks.showSnackBar(
      SnackBar(
        content: const Text('تم حذف الساعة'),
        action: deleted == null
            ? null
            : SnackBarAction(
                label: 'تراجع',
                onPressed: () {
                  final restored = JournalEntry(
                    id: deleted.id,
                    date: deleted.date,
                    hour: deleted.hour,
                    text: deleted.text,
                    category: deleted.category,
                    mood: deleted.mood,
                    goalId: deleted.goalId,
                    syncedToCalendar: deleted.syncedToCalendar,
                    calendarEventId: deleted.calendarEventId,
                  );
                  saveEntry(restored, celebrateIfFirstToday: false);
                },
              ),
      ),
    );
  }

  Future<bool> repairStreakForCurrentMonth() async {
    if (!canRepairStreakThisMonth) return false;
    final repairEntry = StreakService.buildRepairEntry();
    await dependencies.data.upsertEntry(repairEntry);
    final monthKey = StreakService.monthKeyFor(DateTime.now());
    state.lastStreakRepairMonth = monthKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(StreakService.lastRepairMonthPrefsKey, monthKey);
    } catch (_) {}
    state.entries = await dependencies.data.getAllEntries();
    hooks.onChanged();
    hooks.scheduleCloudSync();
    unawaited(hooks.refreshWidgets());
    unawaited(hooks.syncStreakRiskReminder());
    dependencies.haptics.success();
    dependencies.sound.celebrate();
    hooks.showSnack('تم إصلاح سلسلتك بنجاح! 🔥 (إصلاح مجاني واحد شهرياً)');
    return true;
  }

  void setTask(String task) {
    state.currentTask = task;
    hooks.onChanged();
    unawaited(hooks.refreshWidgets());
  }

  void setGoal(String? goalId) {
    if (state.currentGoalId != goalId) {
      state.currentGoalId = goalId;
      state.currentMilestoneId = null;
      if (goalId != null) {
        final match = state.goals.where((g) => g.id == goalId).toList();
        if (match.isNotEmpty) {
          state.currentTask = match.first.title;
        }
      }
    }
    hooks.onChanged();
    unawaited(hooks.refreshWidgets());
  }

  void setMilestone(String? milestoneId) {
    state.currentMilestoneId = milestoneId;
    hooks.onChanged();
    unawaited(hooks.refreshWidgets());
  }

  // ---------- Goals ----------

  Future<void> saveGoal(Goal goal) async {
    await dependencies.data.upsertGoal(goal);
    state.goals = await dependencies.data.getAllGoals();
    hooks.onChanged();
    hooks.scheduleCloudSync();
    unawaited(hooks.syncGoalDeadlineReminders());
  }

  Future<void> deleteGoal(String id) async {
    await dependencies.data.deleteGoal(id);
    state.goals = await dependencies.data.getAllGoals();
    if (state.currentGoalId == id) {
      state.currentGoalId = null;
      state.currentMilestoneId = null;
    }
    hooks.onChanged();
    hooks.scheduleCloudSync();
    unawaited(hooks.syncGoalDeadlineReminders());
  }

  /// The reserved goal a quick-added task lands in when the user picked none.
  ///
  /// One ordinary goal row, rather than a nullable `goal_id` plus a second
  /// loader for unfiled subtasks: it behaves like every other goal, and the
  /// user can rename it or move things out of it (#104, decision 1).
  static const String inboxGoalId = 'g_inbox';
  static const String inboxGoalTitle = 'بدون هدف';

  Future<Goal> ensureInboxGoal() async {
    for (final goal in state.goals) {
      if (goal.id == inboxGoalId) return goal;
    }
    final inbox = Goal(
      id: inboxGoalId,
      title: inboxGoalTitle,
      category: 'شخصي',
      targetHours: 0,
    );
    await dependencies.data.upsertGoal(inbox);
    state.goals = await dependencies.data.getAllGoals();
    hooks.onChanged();
    hooks.scheduleCloudSync();
    return inbox;
  }

  /// Creates one subtask from a quick-add line (#104).
  ///
  /// The values are the chips' values; nothing is inferred here. A line with no
  /// title left is refused before it reaches the store, so the app never
  /// creates an unnamed subtask, and a line with no goal goes to the inbox goal
  /// so it is still somewhere the user can see it.
  Future<GoalMilestone?> quickAddTask({
    required String title,
    String? goalId,
    String? dueDate,
    String? dueTime,
    TaskRecurrence? recurrence,
  }) async {
    final text = title.trim();
    if (text.isEmpty) return null;

    Goal? goal;
    for (final candidate in state.goals) {
      if (candidate.id == goalId) {
        goal = candidate;
        break;
      }
    }
    goal ??= await ensureInboxGoal();

    final milestone = GoalMilestone(
      id: 'm_${DateTime.now().millisecondsSinceEpoch}_'
          '${goal.milestones.length}',
      goalId: goal.id,
      text: text,
      dueDate: dueDate,
      dueTime: dueTime,
      recurrence: recurrence,
    );
    await dependencies.data.upsertGoal(
      goal.copyWith(milestones: [...goal.milestones, milestone]),
    );
    state.goals = await dependencies.data.getAllGoals();
    hooks.onChanged();
    hooks.scheduleCloudSync();
    return milestone;
  }

  /// Ticking a subtask done never touches its priority, and re-opening it
  /// keeps the rank: the priority is the user's own ordering, not a property
  /// of the work being finished (#100).
  Future<void> toggleMilestone(String goalId, String milestoneId, bool done) async {
    final idx = state.goals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final updatedMs = state.goals[idx]
        .milestones
        .map((m) => m.id == milestoneId ? m.copyWith(done: done) : m)
        .toList();
    await dependencies.data.upsertGoal(
      state.goals[idx].copyWith(
        milestones: updatedMs,
        lastWorkedDate: formatDateKey(DateTime.now()),
      ),
    );
    state.goals = await dependencies.data.getAllGoals();
    hooks.onChanged();
    hooks.scheduleCloudSync();
  }

  /// Sets one subtask's priority, or clears it when [priority] is null.
  ///
  /// Clearing writes null, never P4: «بدون أولوية» is a state the user chose
  /// and P4 would claim a ranking nobody picked. The stored order is left
  /// alone here; only the timer's picker re-sorts by priority, and the goals
  /// screen keeps the order the user dragged into place.
  Future<void> setMilestonePriority(
    String goalId,
    String milestoneId,
    int? priority,
  ) async {
    final idx = state.goals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final goal = state.goals[idx];
    final rank = priority == null ? null : priority.clamp(1, 4);
    var found = false;
    final updatedMs = goal.milestones.map((m) {
      if (m.id != milestoneId) return m;
      found = true;
      return rank == null
          ? m.copyWith(clearPriority: true)
          : m.copyWith(priority: rank);
    }).toList();
    if (!found) return;
    await dependencies.data.upsertGoal(goal.copyWith(milestones: updatedMs));
    state.goals = await dependencies.data.getAllGoals();
    hooks.onChanged();
    hooks.scheduleCloudSync();
    unawaited(hooks.syncGoalDeadlineReminders());
  }

  /// Moves one subtask inside its goal and stores the new order.
  ///
  /// [newIndex] is the slot a reorderable list reports, which counts the gap
  /// the row was dropped into before it was lifted out, so moving down is one
  /// slot less than the reported index.
  Future<void> reorderMilestones(
    String goalId,
    int oldIndex,
    int newIndex,
  ) async {
    final idx = state.goals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final goal = state.goals[idx];
    final milestones = [...goal.milestones];
    if (oldIndex < 0 || oldIndex >= milestones.length) return;
    var target = newIndex > oldIndex ? newIndex - 1 : newIndex;
    if (target < 0) target = 0;
    if (target >= milestones.length) target = milestones.length - 1;
    if (target == oldIndex) return;
    final moved = milestones.removeAt(oldIndex);
    milestones.insert(target, moved);
    await dependencies.data.upsertGoal(goal.copyWith(milestones: milestones));
    state.goals = await dependencies.data.getAllGoals();
    hooks.onChanged();
    hooks.scheduleCloudSync();
  }

  Future<void> addHourToGoal(String goalId) async {
    final idx = state.goals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final oldMin = state.goals[idx].totalLoggedMinutes;
    final newMin = oldMin + 60;
    final newHours = newMin ~/ 60;
    final target = state.goals[idx].targetHours;
    await dependencies.data.upsertGoal(
      state.goals[idx].copyWith(
        loggedMinutes: newMin,
        loggedHours: newHours,
        lastWorkedDate: formatDateKey(DateTime.now()),
      ),
    );
    if (target > 0 && oldMin < target * 60 && newMin >= target * 60) {
      dependencies.haptics.success();
    }
    state.goals = await dependencies.data.getAllGoals();
    hooks.onChanged();
    hooks.scheduleCloudSync();
    unawaited(hooks.syncGoalDeadlineReminders());
  }

  void focusGoal(Goal goal) {
    state.currentTask = goal.title;
    state.currentGoalId = goal.id;
    state.currentMilestoneId = null;
    state.tabIndex = 0;
    hooks.onChanged();
  }

  // ---------- Health logs ----------

  Future<void> saveHealthLog(HealthLog log) async {
    await dependencies.data.upsertHealthLog(log);
    state.healthLogs = await dependencies.data.getAllHealthLogs();
    hooks.onChanged();
    hooks.scheduleCloudSync();
  }

  Future<void> claimBonusXp(int xp) async {
    await hooks.updateSettings(
      state.settings.copyWith(bonusXp: state.settings.bonusXp + xp),
    );
  }

  void openCheckinSheet(
    BuildContext context, {
    int? hour,
    JournalEntry? existing,
    String? dateKey,
    String? prefillText,
    String? prefillGoalId,
  }) {
    showAdaptiveModal<void>(
      context: context,
      desktopMaxWidth: SaatyDialogWidth.checkin,
      // A stray click outside a half-written entry would throw it away, so on
      // desktop only Esc and the sheet's own close button end it (#40).
      barrierDismissible: !dependencies.capabilities.isDesktop,
      builder: (ctx) => CheckinSheet(
        initialHour: hour ??
            slotStartForHour(
              DateTime.now().hour,
              state.settings.startHour,
              state.settings.checkinIntervalHours,
            ),
        dateKey: dateKey ?? formatDateKey(DateTime.now()),
        goals: state.goals,
        existingEntry: existing,
        prefillText: prefillText,
        prefillGoalId: prefillGoalId,
        onSave: (saved) => saveEntry(saved),
      ),
    );
  }
}
