import 'package:flutter/foundation.dart';
import '../models/app_models.dart';
import '../services/streak_service.dart';
import '../services/sync_status.dart';
import '../services/update_check_service.dart';
import 'pomodoro_timer.dart';

/// Root session state shared by the facade and its coordinators.
///
/// It is a plain mutable holder: no behaviour, no notifications. Coordinators
/// mutate it and ask the session to repaint through `SessionHooks.onChanged`.
class AppSessionState {
  AppSettings settings = AppSettings();
  int tabIndex = 0;
  bool loading = true;
  bool unlocked = true;

  /// What the shell banner and the settings card show (#35).
  SyncStatus syncStatus = SyncStatus.idle;

  /// The last sync message, kept so the settings card can explain the status.
  String lastSyncMessage = '';

  /// When the last sync attempt started. Drives the refocus cooldown.
  int lastSyncAttemptAt = 0;

  /// Failed round-trips since the last success. Drives the error backoff.
  int consecutiveSyncFailures = 0;

  /// The passphrase banner was dismissed for now. A new needsPassphrase
  /// condition clears it again.
  bool passphraseBannerDismissed = false;

  /// True once the rows behind the shell are in the session.
  ///
  /// The first frame does not wait for them: [loading] clears as soon as the
  /// settings and the lock/onboarding destination are known, and the shell
  /// draws skeletons until this flips. It flips even when the load fails, so
  /// the screens stop pretending to load.
  bool contentLoaded = false;

  /// Bumped every time one of the row lists below is published.
  ///
  /// A startup read that started earlier compares this before it publishes, so
  /// a save that lands mid-read is not overwritten by the older snapshot.
  int contentEpoch = 0;

  List<JournalEntry> _entries = [];
  List<JournalEntry> get entries => _entries;
  set entries(List<JournalEntry> value) {
    _entries = value;
    contentEpoch++;
  }

  List<Goal> _goals = [];
  List<Goal> get goals => _goals;
  set goals(List<Goal> value) {
    _goals = value;
    contentEpoch++;
  }

  List<HealthLog> _healthLogs = [];
  List<HealthLog> get healthLogs => _healthLogs;
  set healthLogs(List<HealthLog> value) {
    _healthLogs = value;
    contentEpoch++;
  }

  List<PomodoroSession> _pomodoroSessions = [];
  List<PomodoroSession> get pomodoroSessions => _pomodoroSessions;
  set pomodoroSessions(List<PomodoroSession> value) {
    _pomodoroSessions = value;
    contentEpoch++;
  }

  List<Habit> _habits = [];
  List<Habit> get habits => _habits;
  set habits(List<Habit> value) {
    _habits = value;
    contentEpoch++;
  }

  List<HabitCheckin> _habitCheckins = [];
  List<HabitCheckin> get habitCheckins => _habitCheckins;
  set habitCheckins(List<HabitCheckin> value) {
    _habitCheckins = value;
    contentEpoch++;
  }

  List<Countdown> _countdowns = [];
  List<Countdown> get countdowns => _countdowns;
  set countdowns(List<Countdown> value) {
    _countdowns = value;
    contentEpoch++;
  }

  List<CalendarEventItem> _todayCalendarEvents = [];
  List<CalendarEventItem> get todayCalendarEvents => _todayCalendarEvents;
  set todayCalendarEvents(List<CalendarEventItem> value) {
    _todayCalendarEvents = value;
    contentEpoch++;
  }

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

  /// True while the single window is showing the Mini Mode surface (#33).
  bool miniModeActive = false;

  /// A start/pause asked for from Mini Mode or the tray.
  ///
  /// The home screen owns the session's start, pause and completion until #71
  /// moves them into TimerSessionController, so the request travels as a signal
  /// the screen picks up instead of a second caller driving the clock.
  int pomodoroControlSignal = 0;
  PomodoroControlCommand pomodoroControlCommand = PomodoroControlCommand.none;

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
        habitCheckins: habitCheckins,
      );

  void dispose() {
    floatingTimerRemainingSec.dispose();
  }
}
