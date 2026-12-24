import 'package:flutter/foundation.dart';
import '../models/app_models.dart';
import '../services/streak_service.dart';
import '../services/update_check_service.dart';

/// Root session state shared by the facade and its coordinators.
///
/// It is a plain mutable holder: no behaviour, no notifications. Coordinators
/// mutate it and ask the session to repaint through `SessionHooks.onChanged`.
class AppSessionState {
  AppSettings settings = AppSettings();
  int tabIndex = 0;
  bool loading = true;
  bool unlocked = true;

  List<JournalEntry> entries = [];
  List<Goal> goals = [];
  List<HealthLog> healthLogs = [];
  List<PomodoroSession> pomodoroSessions = [];
  List<CalendarEventItem> todayCalendarEvents = [];

  String currentTask = 'العمل على أهم مهمة اليوم';
  String? currentGoalId;
  String? currentMilestoneId;

  int focusMinutesToday = 0;
  int pomodorosToday = 0;

  bool cinemaMode = false;
  bool activeTimerRunning = false;
  bool timerMinimized = false;
  final ValueNotifier<int> floatingTimerRemainingSec = ValueNotifier<int>(0);
  int get activeTimerRemainingSec => floatingTimerRemainingSec.value;
  String activeTimerPhaseLabel = '';
  String activeTimerTaskLabel = '';
  int autoStartPomodoroSignal = 0;

  Set<String> claimedDailyQuestIds = {};
  UpdateInfo? availableUpdate;
  String? lastStreakRepairMonth;

  /// Streak summary derived from the current session rows.
  StreakSummary get streakSummary => StreakService.compute(
        entries: entries,
        goals: goals,
        totalPomodoros: settings.totalPomodoros,
        bonusXp: settings.bonusXp,
        streakFreezes: settings.streakFreezes,
        pomodoroSessions: pomodoroSessions,
      );

  void dispose() {
    floatingTimerRemainingSec.dispose();
  }
}
