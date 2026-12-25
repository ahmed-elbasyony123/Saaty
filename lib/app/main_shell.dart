import 'package:flutter/material.dart';

import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import '../widgets/desktop/desktop_shortcuts.dart';
import '../widgets/desktop/desktop_sidebar.dart';
import '../widgets/desktop/desktop_title_bar.dart';
import '../models/app_models.dart';
import '../models/app_tabs.dart';
import '../screens/focus_rooms_screen.dart';
import '../screens/goals_screen.dart';
import '../screens/health_coach_screen.dart';
import '../screens/home_screen.dart';
import '../screens/insights_screen.dart';
import '../screens/journal_screen.dart';
import '../screens/lock_screen.dart';
import '../screens/pro_screen.dart';
import '../screens/settings/settings_category.dart';
import '../screens/settings_screen.dart';
import '../screens/shop_screen.dart';
import '../screens/streaks_screen.dart';
import '../services/pomodoro_service.dart';
import '../screens/summary_dashboard_screen.dart';
import '../screens/watch_screen.dart';
import '../screens/zen_timer_screen.dart';
import '../services/clerk_auth_service.dart';
import '../services/export_service.dart';
import '../services/haptic_service.dart';
import '../services/notification_service.dart';
import '../services/notion_service.dart';
import '../state/app_controller.dart';
import '../widgets/app_tour_overlay.dart';
import '../widgets/e2ee_passphrase_banner.dart';
import '../widgets/quick_add_sheet.dart';
import '../widgets/e2ee_passphrase_dialog.dart';
import '../widgets/startup_skeleton.dart';

/// Primary authenticated/onboarded application shell holding the 5 main tabs,
/// navigation rail/bar, `WatchScreen` capability guard, floating timer pill,
/// tour overlay, and PIN lock screen.
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  AppController get controller => widget.controller;

  /// Desktop settings open inside the shell, beside the sidebar (#32), so the
  /// state that says "settings is showing" lives here and not in a route.
  bool _settingsOpen = false;
  SettingsCategory _settingsCategory = SettingsCategory.accountSync;

  void _openSettings(BuildContext context) {
    final c = controller;
    if (c.capabilities.isDesktop) {
      HapticService.tap();
      setState(() => _settingsOpen = true);
      return;
    }
    // The phone keeps the pushed page with a back button.
    _pushSettingsPage(context);
  }

  void _closeSettings() {
    if (!_settingsOpen) return;
    setState(() => _settingsOpen = false);
  }

  /// The banner's action: collect a passphrase and let the coordinator verify
  /// it against the account's ciphertext before anything is enabled (#35).
  Future<void> _openPassphraseDialog(BuildContext ctx) async {
    final c = controller;
    final applied = await E2eePassphraseDialog.show(
      ctx,
      changeExisting: false,
      onSubmit: ({
        required String current,
        required String next,
      }) async =>
          c.setUpE2eePassphrase(next),
    );
    if (applied) c.showSnack('تم تفعيل التشفير ✓');
  }

  /// The phone keeps the pushed settings page with a back button; the desktop
  /// reaches settings as a pane inside the shell instead (#32).
  void _pushSettingsPage(BuildContext ctx) {
    Navigator.of(ctx).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('الإعدادات والمزامنة')),
          body: _settingsScreen(ctx),
        ),
      ),
    );
  }

  /// One settings widget for both ways in, so the pushed page and the desktop
  /// pane can never offer different sections.
  Widget _settingsScreen(BuildContext ctx, {bool embedded = false}) {
    final c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => SettingsScreen(
          settings: c.settings,
          onSettingsChanged: (s) async {
            await c.updateSettings(s);
          },
          onTestReminder: () =>
              NotificationService.instance.showTestReminder(
                c.settings.reminderMode,
                soundKey: c.settings.notificationSoundKey,
              ),
          onTestRecap: () => NotificationService.instance.showTestRecap(
            soundKey: c.settings.notificationSoundKey,
          ),
          onSendToNotion: () async {
            final res = await NotionService.publishDayToNotion(
              settings: c.settings,
              dateKey: formatDateKey(DateTime.now()),
              entries: c.entries,
            );
            c.showSnack(res.message);
          },
          onGoogleSignInToggle: c.handleGoogleSignInToggle,
          onSyncCalendarNow: c.syncCalendarNow,
          onCloudSyncNow: c.handleCloudSyncNow,
          onExportObsidian: () async {
            final sum = c.streakSummary;
            final outcome = await ExportService.sendToObsidian(
              dateKey: formatDateKey(DateTime.now()),
              entries: c.entries,
              goals: c.goals,
              streakDays: sum.currentStreak,
            );
            c.showSnack(switch (outcome) {
              ObsidianExportOutcome.opened =>
                'تم فتح يوميات اليوم في Obsidian ✓',
              ObsidianExportOutcome.savedToFile =>
                'تم حفظ ملف Markdown — افتحه من Obsidian',
              ObsidianExportOutcome.cancelled =>
                'اتلغى التصدير — مفيش ملف اتحفظ.',
            });
          },
          onOpenPro: () {
            Navigator.of(
              ctx,
            ).push(MaterialPageRoute(builder: (_) => const ProScreen()));
          },
          onRescheduleReminders: c.rescheduleRemindersNow,
          onClearLocalData: ({required bool onboardingDone}) =>
              c.resetLocalData(
                onboardingDone: onboardingDone,
                keepSyncUserId: ClerkAuthService.instance.userId,
              ),
          onResetCloudAccount: c.resetCloudAccount,
          syncStatus: c.syncStatus,
          lastSyncMessage: c.lastSyncMessage,
          onSignOutPlan: c.signOutPlan,
          onSetupE2eePassphrase: c.setUpE2eePassphrase,
          onChangeE2eePassphrase: c.changeE2eePassphrase,
          onBackupRestored: c.reloadFromDatabase,
          onCheckForUpdate: () => c.checkForAppUpdate(force: true),
          onRecenterWindow: c.resetWindowPosition,
          onReplayTour: () {
            Navigator.of(ctx).pop();
            c.updateSettings(c.settings.copyWith(tourDone: false));
          },
        embeddedCategory: embedded ? _settingsCategory : null,
        onSelectCategory: embedded
            ? (category) => setState(() => _settingsCategory = category)
            : null,
        onClose: embedded ? _closeSettings : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final streakSummary = c.streakSummary;
    final cinemaMode = c.cinemaMode;
    // The bar shows the modules the user kept and the tabs they did not hide;
    // `activeTab` is where the shell actually renders, so a tab that just
    // became hidden falls back to Home instead of blanking the shell.
    final bar = BottomTabLayout.visible(c.settings);
    final activeTab = BottomTabLayout.effective(c.settings, c.tabIndex);

    return Builder(
      builder: (ctx) {
        final isDesktopWindow = MediaQuery.sizeOf(ctx).width >= 800;
        final shell = Stack(
          children: [
            Scaffold(
              backgroundColor: cinemaMode ? const Color(0xFF0B1120) : null,
              // A desktop window draws its own 38 px title bar, so the mobile
              // AppBar would be a second, scattered header over the full width.
              appBar: (cinemaMode || isDesktopWindow)
                  ? null
                  : AppBar(
                      title: const Text(
                        'ساعتي',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      actions: [
                        if (c.settings.streaksEnabled)
                          InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => c.setTab(SaatyTab.streaks.index),
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFFFF9600,
                                ).withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.local_fire_department_rounded,
                                    color: Color(0xFFFF9600),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    // The streak is computed from the rows, which
                                    // may still be loading.
                                    c.contentLoaded
                                        ? '${streakSummary.currentStreak}'
                                        : '…',
                                    style: const TextStyle(
                                      color: Color(0xFFFF9600),
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (c.settings.journalEnabled)
                          IconButton(
                            tooltip: 'سجّل الساعة الحالية',
                            onPressed: () => c.openCheckinSheet(
                              ctx,
                              hour: slotStartForHour(
                                DateTime.now().hour,
                                c.settings.startHour,
                                c.settings.checkinIntervalHours,
                              ),
                            ),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        IconButton(
                          tooltip: 'الإعدادات',
                          onPressed: () => _openSettings(ctx),
                          icon: const Icon(Icons.settings_outlined),
                        ),
                      ],
                    ),
              body: LayoutBuilder(
                builder: (context, constraints) {
                  // Auto-activate Wear OS watch interface on smartwatch screens (Android only)
                  if (c.capabilities.shouldAutoActivateWatchMode(
                    maxWidth: constraints.maxWidth,
                    maxHeight: constraints.maxHeight,
                  )) {
                    return WatchScreen(
                      focusMinutes: c.settings.focusMinutes,
                      streakDays: streakSummary.currentStreak,
                      goals: c.goals,
                      onQuickLog: (entry) => c.saveEntry(entry),
                    );
                  }
                  final isWide = constraints.maxWidth >= 800;
                  // The rows behind the shell may still be loading. Draw the
                  // layout's shape instead of a screen of zeroes that reads as
                  // "nothing logged today".
                  final content = c.contentLoaded
                      ? IndexedStack(
                          index: activeTab.index,
                          children: [
                            HomeScreen(
                              controller: c.timer,
                              settings: c.settings,
                              entries: c.entries,
                              goals: c.goals,
                              countdowns: c.countdowns,
                              onSaveCountdown: c.saveCountdown,
                              onDeleteCountdown: c.deleteCountdown,
                              todayCalendarEvents: c.todayCalendarEvents,
                              currentTask: c.currentTask,
                              currentGoalId: c.currentGoalId,
                              currentMilestoneId: c.currentMilestoneId,
                              focusMinutesToday: c.focusMinutesToday,
                              pomodorosToday: c.pomodorosToday,
                              currentStreak: streakSummary.currentStreak,
                              cinemaMode: cinemaMode,
                              onTaskChanged: c.setTask,
                              onGoalChanged: c.setGoal,
                              onMilestoneChanged: c.setMilestone,
                              onToggleMilestone: c.toggleMilestone,
                              onOpenCheckin:
                                  ({
                                    hour,
                                    dateKey,
                                    prefillText,
                                    prefillGoalId,
                                  }) => c.openCheckinSheet(
                                    ctx,
                                    hour: hour,
                                    dateKey: dateKey,
                                    prefillText: prefillText,
                                    prefillGoalId: prefillGoalId,
                                  ),
                              onTestReminder: () =>
                                  NotificationService.instance.showTestReminder(
                                    c.settings.reminderMode,
                                    soundKey: c.settings.notificationSoundKey,
                                  ),
                              onOpenFocusRooms: () {
                                Navigator.of(ctx).push(
                                  MaterialPageRoute(
                                    builder: (_) => FocusRoomsScreen(
                                      settings: c.settings,
                                      userName: c.settings.displayName,
                                      userAvatar: c.settings.avatarEmoji,
                                      onCompleteRoomSessionXp: (xp) {
                                        c.claimBonusXp(xp);
                                      },
                                    ),
                                  ),
                                );
                              },
                              onOpenHealthCoach: () {
                                Navigator.of(ctx).push(
                                  MaterialPageRoute(
                                    builder: (_) => HealthCoachScreen(
                                      entries: c.entries,
                                      goals: c.goals,
                                      healthLogs: c.healthLogs,
                                      onSaveHealthLog: (log) async {
                                        await c.saveHealthLog(log);
                                      },
                                    ),
                                  ),
                                );
                              },
                              onOpenWatchMode: c.capabilities.supportsWatchMode
                                  ? () {
                                      Navigator.of(ctx).push(
                                        MaterialPageRoute(
                                          builder: (_) => WatchScreen(
                                            focusMinutes:
                                                c.settings.focusMinutes,
                                            streakDays:
                                                streakSummary.currentStreak,
                                            goals: c.goals,
                                            onQuickLog: (entry) =>
                                                c.saveEntry(entry),
                                            onExitWatchPreview: () =>
                                                Navigator.of(ctx).pop(),
                                          ),
                                        ),
                                      );
                                    }
                                  : null,
                              onOpenSummary: () {
                                Navigator.of(ctx).push(
                                  MaterialPageRoute(
                                    builder: (_) => SummaryDashboardScreen(
                                      entries: c.entries,
                                      goals: c.goals,
                                      streakDays: streakSummary.currentStreak,
                                      focusMinutesToday: c.focusMinutesToday,
                                      mascotAccessory:
                                          c.settings.mascotAccessory,
                                      startHour: c.settings.startHour,
                                      endHour: c.settings.endHour,
                                      checkinIntervalHours:
                                          c.settings.checkinIntervalHours,
                                    ),
                                  ),
                                );
                              },
                              onOpenShop: () {
                                Navigator.of(ctx).push(
                                  MaterialPageRoute(
                                    builder: (_) => ListenableBuilder(
                                      listenable: c,
                                      builder: (_, __) => ShopScreen(
                                        availableXp:
                                            (c.streakSummary.totalXp -
                                                    c.settings.spentXp)
                                                .clamp(0, 10000000),
                                        settings: c.settings,
                                        onUpdateSettings: c.updateSettings,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              autoStartPomodoroSignal:
                                  c.autoStartPomodoroSignal,
                              pomodoroControlSignal: c.pomodoroControlSignal,
                              pomodoroControlCommand: c.pomodoroControlCommand,
                              availableUpdate: c.availableUpdate,
                              onDismissUpdate: c.dismissUpdateBanner,
                              onOpenZen: () {
                                Navigator.of(ctx).push(
                                  MaterialPageRoute(
                                    builder: (_) => ZenTimerScreen(
                                      initialMinutes: c.settings.focusMinutes,
                                      currentTask: c.currentTask,
                                      mascotAccessory:
                                          c.settings.mascotAccessory,
                                      onSessionCompleted: () async {
                                        await c.recordPomodoroSession(
                                          durationMinutes:
                                              c.settings.focusMinutes,
                                          goalId: c.currentGoalId,
                                          milestoneId: c.currentMilestoneId,
                                          taskText: c.currentTask,
                                          isManual: false,
                                          hardMode: false,
                                          alreadyCountedMinutesInTodayStats:
                                              false,
                                        );
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                            JournalScreen(
                              settings: c.settings,
                              entries: c.entries,
                              goals: c.goals,
                              todayCalendarEvents: c.todayCalendarEvents,
                              onOpenCheckin:
                                  ({hour, existing, dateKey, prefillText}) =>
                                      c.openCheckinSheet(
                                        ctx,
                                        hour: hour,
                                        existing: existing,
                                        dateKey: dateKey,
                                        prefillText: prefillText,
                                      ),
                              onDeleteEntry: (id) async {
                                await c.deleteEntry(id);
                              },
                              onSyncEntryToCalendar: (entry) async {
                                await c.syncEntryToCalendar(entry);
                              },
                            ),
                            StreaksScreen(
                              summary: streakSummary,
                              settings: c.settings,
                              totalLoggedHours: c.entries.length,
                              entries: c.entries,
                              goals: c.goals,
                              pomodoroSessions: c.pomodoroSessions,
                              habitWeeks: c.habitWeeks,
                              archivedHabits: c.archivedHabits,
                              onSaveHabit: c.saveHabit,
                              onToggleHabitToday: c.toggleHabitToday,
                              onArchiveHabit: c.archiveHabit,
                              onDeleteHabit: c.deleteHabit,
                              isActive: c.tabIndex == SaatyTab.streaks.index,
                              onClaimChestXp: (xp) {
                                c.claimBonusXp(xp);
                              },
                              onOpenShop: () {
                                Navigator.of(ctx).push(
                                  MaterialPageRoute(
                                    builder: (_) => ListenableBuilder(
                                      listenable: c,
                                      builder: (_, __) => ShopScreen(
                                        availableXp:
                                            (c.streakSummary.totalXp -
                                                    c.settings.spentXp)
                                                .clamp(0, 10000000),
                                        settings: c.settings,
                                        onUpdateSettings: c.updateSettings,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              onOpenFocusRooms: () {
                                Navigator.of(ctx).push(
                                  MaterialPageRoute(
                                    builder: (_) => FocusRoomsScreen(
                                      settings: c.settings,
                                      userName: c.settings.displayName,
                                      userAvatar: c.settings.avatarEmoji,
                                      onCompleteRoomSessionXp: (xp) {
                                        c.claimBonusXp(xp);
                                      },
                                    ),
                                  ),
                                );
                              },
                              onLeagueOpened: () => c.scheduleAutoCloudSync(),
                              dailyQuests: c.todayDailyQuests,
                              onClaimDailyQuest: c.claimDailyQuest,
                              canRepairStreak: c.canRepairStreakThisMonth,
                              onRepairStreak: () async {
                                await c.repairStreakForCurrentMonth();
                              },
                            ),
                            InsightsScreen(
                              entries: c.entries,
                              goals: c.goals,
                              healthLogs: c.healthLogs,
                              pomodoroSessions: c.pomodoroSessions,
                              onDeletePomodoroSession: c.deletePomodoroSession,
                              settings: c.settings,
                              onFocusStaleGoal: c.focusGoal,
                              onApplyAdaptivePomodoro: (fMin, bMin) {
                                c.applyAdaptivePomodoro(fMin, bMin);
                              },
                              onOpenSummary: () {
                                Navigator.of(ctx).push(
                                  MaterialPageRoute(
                                    builder: (_) => SummaryDashboardScreen(
                                      entries: c.entries,
                                      goals: c.goals,
                                      streakDays: streakSummary.currentStreak,
                                      focusMinutesToday: c.focusMinutesToday,
                                      mascotAccessory:
                                          c.settings.mascotAccessory,
                                      startHour: c.settings.startHour,
                                      endHour: c.settings.endHour,
                                      checkinIntervalHours:
                                          c.settings.checkinIntervalHours,
                                    ),
                                  ),
                                );
                              },
                              onOpenHealthCoach: () {
                                Navigator.of(ctx).push(
                                  MaterialPageRoute(
                                    builder: (_) => HealthCoachScreen(
                                      entries: c.entries,
                                      goals: c.goals,
                                      healthLogs: c.healthLogs,
                                      onSaveHealthLog: (log) async {
                                        await c.saveHealthLog(log);
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                            GoalsScreen(
                              goals: c.goals,
                              entries: c.entries,
                              pomodoroSessions: c.pomodoroSessions,
                              onSaveGoal: (goal) async {
                                await c.saveGoal(goal);
                              },
                              onDeleteGoal: (id) async {
                                await c.deleteGoal(id);
                              },
                              onToggleMilestone: (goalId, mId, done) async {
                                await c.toggleMilestone(goalId, mId, done);
                              },
                              onAddHour: (goalId) async {
                                await c.addHourToGoal(goalId);
                              },
                              onFocusGoal: c.focusGoal,
                              onReorderMilestones: c.reorderMilestones,
                              onSetMilestonePriority: c.setMilestonePriority,
                              onSetMilestoneRecurrence:
                                  c.setMilestoneRecurrence,
                              onOpenQuickAdd: () => showQuickAddSheet(
                                context: ctx,
                                goals: c.goals,
                                onSave: (draft) => c.quickAddTask(
                                  title: draft.title,
                                  goalId: draft.goalId,
                                  dueDate: draft.date,
                                  dueTime: draft.time,
                                  recurrence: draft.recurrence,
                                ),
                              ),
                            ),
                          ],
                        )
                      : const StartupSkeleton();
                  // Settings is a pane inside the shell on desktop (#32), not a
                  // route: it renders where the tabs render, beside the sidebar.
                  final visibleContent = (_settingsOpen && isWide)
                      ? _settingsScreen(ctx, embedded: true)
                      : content;
                  if (!isWide) return content;
                  // The shell owns the window: a title bar across the top, the
                  // sidebar next to the content with a gutter, and a content
                  // column that scales with the window instead of sitting in a
                  // fixed mobile strip.
                  final metrics = SaatyMetrics.forWidth(constraints.maxWidth);
                  const gutter = SaatyMetrics.contentGutter;
                  return SaatyPaletteScope(
                    palette: SaatyPalette.of(Theme.of(context).brightness),
                    metrics: metrics,
                    child: Column(
                      children: [
                        DesktopTitleBar(
                          title: _settingsOpen ? 'الإعدادات' : activeTab.label,
                          streakDays:
                              c.settings.streaksEnabled && c.contentLoaded
                              ? streakSummary.currentStreak
                              : null,
                          onMinimize: () => c.dependencies.window.minimize(),
                          onMaximizeToggle: () =>
                              c.dependencies.window.toggleMaximize(),
                          onClose: () => c.dependencies.window.close(),
                          onDragStart: () =>
                              c.dependencies.window.startDragging(),
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              DesktopSidebar(
                                tabs: bar,
                                activeTab: activeTab,
                                metrics: metrics,
                                onSelectTab: (index) {
                                  HapticService.select();
                                  c.selectDestination(index);
                                },
                                onQuickCheckin: c.settings.journalEnabled
                                    ? () => c.openCheckinSheet(
                                        ctx,
                                        hour: slotStartForHour(
                                          DateTime.now().hour,
                                          c.settings.startHour,
                                          c.settings.checkinIntervalHours,
                                        ),
                                      )
                                    : null,
                                onOpenSettings: () => _openSettings(ctx),
                                settingsSelected: _settingsOpen,
                                onLock: c.lockActive ? c.lockNow : null,
                                streakDays:
                                    c.settings.streaksEnabled && c.contentLoaded
                                    ? streakSummary.currentStreak
                                    : null,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: gutter,
                                  ),
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: metrics.contentMaxWidth,
                                      ),
                                      child: visibleContent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              bottomNavigationBar:
                  (cinemaMode ||
                      MediaQuery.of(ctx).size.width >= 800 ||
                      bar.length < 2)
                  ? null
                  : NavigationBar(
                      selectedIndex: bar.indexOf(activeTab),
                      onDestinationSelected: (i) {
                        HapticService.select();
                        c.selectDestination(bar[i].index);
                      },
                      destinations: [
                        for (final tab in bar)
                          NavigationDestination(
                            icon: Icon(tab.icon),
                            selectedIcon: Icon(tab.selectedIcon),
                            label: tab.label,
                          ),
                      ],
                    ),
            ),
            if (c.showPassphraseBanner &&
                !cinemaMode &&
                !(c.lockActive && !c.unlocked))
              Positioned(
                // On desktop the window draws its own 38 px title bar, so the
                // banner sits under it instead of covering the drag area.
                top: isDesktopWindow ? 38 : 0,
                left: 0,
                right: 0,
                child: E2eePassphraseBanner(
                  onEnterPassphrase: () => _openPassphraseDialog(ctx),
                  onDismiss: c.dismissPassphraseBanner,
                ),
              ),
            if (c.activeTimerRunning && c.timerMinimized && !cinemaMode)
              _FloatingTimerPill(controller: c),
            if (!c.settings.tourDone &&
                !cinemaMode &&
                !(c.lockActive && !c.unlocked))
              AppTourOverlay(
                onSwitchTab: c.setTab,
                onFinished: () =>
                    c.updateSettings(c.settings.copyWith(tourDone: true)),
              ),
            if (c.lockActive && !c.unlocked)
              Positioned.fill(
                child: LockScreen(
                  expectedPinHash: c.settings.pinHash,
                  onUnlocked: c.markUnlocked,
                ),
              ),
          ],
        );
        if (!c.capabilities.isDesktop) return shell;
        // In-window shortcuts (#32). They are bound here, at the shell, so
        // they work from any tab and never from behind the PIN screen.
        return DesktopShortcutHost(
          enabled: !(c.lockActive && !c.unlocked),
          onStartPause: c.timer.toggleStartPause,
          onQuickCheckin: c.settings.journalEnabled
              ? () => c.openCheckinSheet(
                    ctx,
                    hour: slotStartForHour(
                      DateTime.now().hour,
                      c.settings.startHour,
                      c.settings.checkinIntervalHours,
                    ),
                  )
              : null,
          onToggleMiniMode: () => c.toggleMiniMode(),
          onLockNow: c.lockActive ? c.lockNow : null,
          onOpenSettings: () => _openSettings(ctx),
          onSelectTab: (index) {
            if (index < 0 || index >= bar.length) return;
            HapticService.select();
            c.selectDestination(bar[index].index);
          },
          onEscape: _settingsOpen
              ? _closeSettings
              : (c.cinemaMode ? () => c.setCinemaMode(false) : null),
          child: shell,
        );
      },
    );
  }
}

class _FloatingTimerPill extends StatelessWidget {
  const _FloatingTimerPill({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final desktop = MediaQuery.of(context).size.width >= 800;
    if (desktop) {
      // A compact pill at the bottom of the content area. The sidebar lives on
      // the right in RTL, so anchoring to the left edge clears it entirely
      // instead of drawing a bar across the whole window and over Settings.
      return Positioned(
        left: 24,
        bottom: 18,
        width: 320,
        child: _pillBody(context, c),
      );
    }
    return Positioned(
      left: 16,
      right: 16,
      bottom: 92,
      child: _pillBody(context, c),
    );
  }

  Widget _pillBody(BuildContext context, AppController c) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(20),
      color: const Color(0xFF0F172A),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticService.tap();
          c.restoreFullTimer();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF14B8A6).withValues(alpha: 0.55),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFF14B8A6).withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.timer_rounded,
                  color: Color(0xFF14B8A6),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.activeTimerPhaseLabel.isNotEmpty
                          ? c.activeTimerPhaseLabel
                          : 'تركيز',
                      style: const TextStyle(
                        color: Color(0xFF5EEAD4),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      c.activeTimerTaskLabel.isNotEmpty
                          ? c.activeTimerTaskLabel
                          : 'جلسة تركيز جارية',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF14B8A6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ValueListenableBuilder<int>(
                  valueListenable: c.floatingTimerRemainingSec,
                  builder: (_, remSec, __) => Text(
                    // The pill draws the same number every other surface does,
                    // including the `+MM:SS` of a session in overtime.
                    PomodoroService.formatClock(remSec),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.open_in_full_rounded,
                color: Colors.white70,
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
