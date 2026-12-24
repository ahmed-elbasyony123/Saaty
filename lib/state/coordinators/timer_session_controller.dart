import 'dart:async';

import '../../models/app_models.dart';
import '../../platform/platform.dart';
import '../../services/app_log.dart';
import '../../services/pomodoro_service.dart';
import '../../services/streak_service.dart';
import '../app_session_state.dart';
import '../pomodoro_timer.dart';
import '../session_hooks.dart';
import 'busy_hours.dart';

/// The window a finished Pomodoro covered: it began [minutes] before
/// [endedAt]. The date key comes from the start, so a session that crosses
/// midnight is recorded under the day it began.
({DateTime startedAt, String dateKey}) pomodoroSessionWindow(
  DateTime endedAt,
  int minutes,
) {
  final startedAt = endedAt.subtract(Duration(minutes: minutes));
  return (startedAt: startedAt, dateKey: formatDateKey(startedAt));
}

/// Owns the live focus session: the floating timer, cinema/minimised mode,
/// Pomodoro recording and today's focus counters.
class TimerSessionController {
  TimerSessionController({
    required this.dependencies,
    required this.state,
    required this.hooks,
  });

  /// The live countdown shared by Full Mode, Mini Mode and the tray.
  final PomodoroTimer timer = PomodoroTimer();

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;

  void setCinemaMode(bool active) {
    if (state.cinemaMode == active) return;
    state.cinemaMode = active;
    if (active) state.timerMinimized = false;
    hooks.onChanged();
  }

  void updateFloatingTimer({
    required bool running,
    required int remainingSec,
    required String phaseLabel,
    required String taskLabel,
  }) {
    final prevRunning = state.activeTimerRunning;
    final prevMinimized = state.timerMinimized;
    final structuralChange =
        state.activeTimerRunning != running ||
        state.activeTimerPhaseLabel != phaseLabel ||
        state.activeTimerTaskLabel != taskLabel;
    state.activeTimerRunning = running;
    state.activeTimerPhaseLabel = phaseLabel;
    state.activeTimerTaskLabel = taskLabel;
    if (!running) {
      state.timerMinimized = false;
    }
    if (state.floatingTimerRemainingSec.value != remainingSec) {
      state.floatingTimerRemainingSec.value = remainingSec;
    }
    if (!prevRunning && running && remainingSec > 0) {
      unawaited(
        suppressHourlyUntil(
          DateTime.now().add(Duration(seconds: remainingSec + 60)),
        ),
      );
    }
    if (structuralChange || prevMinimized != state.timerMinimized) {
      hooks.onChanged();
    }
  }

  /// Suppresses hourly check-up notifications until [muteUntil] (e.g. while
  /// the user is actively inside the app or running a Pomodoro session).
  Future<void> suppressHourlyUntil(DateTime muteUntil) async {
    await dependencies.reminders.scheduleHourlyReminders(
      state.settings,
      busyHours: busyHoursFor(state.todayCalendarEvents),
      muteUntil: muteUntil,
    );
  }

  void minimizeTimer() {
    if (!state.activeTimerRunning) return;
    state.timerMinimized = true;
    state.cinemaMode = false;
    hooks.onChanged();
  }

  void restoreFullTimer() {
    if (!state.activeTimerRunning) return;
    state.timerMinimized = false;
    state.tabIndex = 0;
    state.cinemaMode = true;
    hooks.onChanged();
  }

  Future<void> addFocusStats(int addMinutes, bool completedPomodoro) async {
    state.focusMinutesToday += addMinutes;
    if (completedPomodoro) {
      state.pomodorosToday += 1;
      state.settings = state.settings.copyWith(
        totalPomodoros: state.settings.totalPomodoros + 1,
      );
      await dependencies.settings.saveSettings(state.settings);
    }
    hooks.onChanged();
    await dependencies.settings.saveTodayStats(
      state.focusMinutesToday,
      state.pomodorosToday,
    );
    try {
      await hooks.refreshWidgets();
    } catch (e, st) {
      logError('updateWidget', e, st);
    }
  }

  /// Records a completed (or manually logged) Pomodoro session, credits the
  /// elapsed minutes to the selected Goal and Subtask (Milestone), updates
  /// daily/lifetime stats, and returns the XP earned.
  Future<int> recordPomodoroSession({
    required int durationMinutes,
    String? goalId,
    String? milestoneId,
    String taskText = '',
    String? dateKey,
    bool isManual = false,
    bool hardMode = false,
    bool alreadyCountedMinutesInTodayStats = false,
    List<PomodoroSegment> segments = const [],
  }) async {
    final safeMin = durationMinutes.clamp(1, 360);
    final effectiveHardMode = dependencies.capabilities.effectiveHardMode(
      hardMode,
    );
    // The session really began [safeMin] minutes ago: stamp it with that
    // moment, not with the instant it finished, so a session that crosses
    // midnight is filed under the day and hour it actually happened.
    final endedAt = DateTime.now();
    final window = pomodoroSessionWindow(endedAt, safeMin);
    final startedAt = window.startedAt;
    final todayKey = formatDateKey(endedAt);
    // A session belongs to the day and hour it started in, so one that runs
    // past midnight is still filed under the day the user actually studied.
    final sessionDate = dateKey ?? window.dateKey;
    final xpEarned = isManual
        ? 0
        : StreakService.calculatePomodoroXp(
            durationMinutes: safeMin,
            hardMode: effectiveHardMode,
            currentStreak: state.streakSummary.currentStreak,
          );

    final session = PomodoroSession(
      id: PomodoroService.newSessionId(),
      date: sessionDate,
      startedAt: startedAt.millisecondsSinceEpoch,
      durationMinutes: safeMin,
      goalId: goalId,
      milestoneId: milestoneId,
      taskText: taskText.trim(),
      isManual: isManual,
      xpEarned: xpEarned,
      hardMode: effectiveHardMode,
      segments: segments.where((s) => s.minutes > 0).toList(),
    );
    await dependencies.data.insertPomodoroSession(session);

    // Credit the minutes to the goals and subtasks they were spent on. A
    // session that switched subtasks mid-way hands each stretch to the subtask
    // that was on screen for it.
    final attribution = pomodoroAttribution(
      totalMinutes: safeMin,
      segments: session.segments,
      goalId: goalId,
      milestoneId: milestoneId,
    );
    for (final entry in attribution.byGoal.entries) {
      final idx = state.goals.indexWhere((g) => g.id == entry.key);
      if (idx < 0) continue;
      final g = state.goals[idx];
      final newMin = g.totalLoggedMinutes + entry.value;
      final updatedMilestones = g.milestones
          .map(
            (m) => attribution.byMilestone.containsKey(m.id)
                ? m.copyWith(
                    spentMinutes:
                        m.spentMinutes + attribution.byMilestone[m.id]!,
                  )
                : m,
          )
          .toList();
      await dependencies.data.upsertGoal(
        g.copyWith(
          loggedMinutes: newMin,
          loggedHours: newMin ~/ 60,
          lastWorkedDate: sessionDate,
          milestones: updatedMilestones,
        ),
      );
    }

    if (sessionDate == todayKey) {
      if (!alreadyCountedMinutesInTodayStats) {
        state.focusMinutesToday += safeMin;
      }
      state.pomodorosToday += 1;
      await dependencies.settings.saveTodayStats(
        state.focusMinutesToday,
        state.pomodorosToday,
      );
    }

    if (!isManual) {
      state.settings = state.settings.copyWith(
        totalPomodoros: state.settings.totalPomodoros + 1,
      );
      await dependencies.settings.saveSettings(state.settings);
    }

    state.goals = await dependencies.data.getAllGoals();
    state.pomodoroSessions = await dependencies.data.getAllPomodoroSessions();
    hooks.onChanged();
    hooks.scheduleCloudSync();
    unawaited(hooks.syncStreakRiskReminder());

    try {
      await hooks.refreshWidgets();
    } catch (e, st) {
      logError('updateWidgetAfterPomo', e, st);
    }
    return xpEarned;
  }

  Future<void> deletePomodoroSession(PomodoroSession session) async {
    await dependencies.data.deletePomodoroSession(session.id);

    // Take the minutes back off the same goals and subtasks they went to.
    final attribution = pomodoroAttribution(
      totalMinutes: session.durationMinutes,
      segments: session.segments,
      goalId: session.goalId,
      milestoneId: session.milestoneId,
    );
    for (final entry in attribution.byGoal.entries) {
      final idx = state.goals.indexWhere((g) => g.id == entry.key);
      if (idx < 0) continue;
      final g = state.goals[idx];
      final newMin = (g.totalLoggedMinutes - entry.value).clamp(0, 6000000);
      final updatedMilestones = g.milestones
          .map(
            (m) => attribution.byMilestone.containsKey(m.id)
                ? m.copyWith(
                    spentMinutes:
                        (m.spentMinutes - attribution.byMilestone[m.id]!)
                            .clamp(0, 6000000),
                  )
                : m,
          )
          .toList();
      await dependencies.data.upsertGoal(
        g.copyWith(
          loggedMinutes: newMin,
          loggedHours: newMin ~/ 60,
          milestones: updatedMilestones,
        ),
      );
    }

    final todayKey = formatDateKey(DateTime.now());
    if (session.date == todayKey) {
      state.focusMinutesToday =
          (state.focusMinutesToday - session.durationMinutes).clamp(0, 100000);
      state.pomodorosToday = (state.pomodorosToday - 1).clamp(0, 10000);
      await dependencies.settings.saveTodayStats(
        state.focusMinutesToday,
        state.pomodorosToday,
      );
    }
    if (!session.isManual && state.settings.totalPomodoros > 0) {
      state.settings = state.settings.copyWith(
        totalPomodoros: (state.settings.totalPomodoros - 1).clamp(0, 1000000),
      );
      await dependencies.settings.saveSettings(state.settings);
    }

    state.goals = await dependencies.data.getAllGoals();
    state.pomodoroSessions = await dependencies.data.getAllPomodoroSessions();
    hooks.onChanged();
    unawaited(hooks.refreshWidgets());
    hooks.showSnack('تم حذف الجلسة من السجل');
  }

  Future<void> applyAdaptivePomodoro(int focusMin, int breakMin) async {
    await hooks.updateSettings(
      state.settings.copyWith(
        focusMinutes: focusMin,
        shortBreakMinutes: breakMin,
      ),
    );
    hooks.showSnack(
      'تم تعديل البومودورو تلقائياً: $focusMin د تركيز / $breakMin د راحة ✓',
    );
  }
}
