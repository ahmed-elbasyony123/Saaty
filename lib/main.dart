import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:home_widget/home_widget.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'models/app_models.dart';
import 'screens/goals_screen.dart';
import 'screens/home_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/pro_screen.dart';
import 'screens/settings_screen.dart';
import 'services/export_service.dart';
import 'services/notion_service.dart';
import 'screens/streaks_screen.dart';
import 'screens/focus_rooms_screen.dart';
import 'screens/health_coach_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/watch_screen.dart';
import 'screens/summary_dashboard_screen.dart';
import 'screens/shop_screen.dart';
import 'screens/zen_timer_screen.dart';
import 'services/cloud_sync_service.dart';
import 'services/database_service.dart';
import 'services/google_calendar_sync_service.dart';
import 'services/notification_service.dart';
import 'services/settings_service.dart';
import 'services/streak_service.dart';
import 'services/widget_service.dart';
import 'widgets/checkin_sheet.dart';
import 'widgets/streak_celebration_dialog.dart';

void main() {
  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();
      FlutterError.onError = (FlutterErrorDetails details) {
        FlutterError.presentError(details);
      };
      ErrorWidget.builder = (FlutterErrorDetails details) {
        return Material(
          color: const Color(0xFFF8F7F4),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.info_outline, size: 48, color: Color(0xFF0F766E)),
                  const SizedBox(height: 12),
                  const Text(
                    'حدث خطأ غير متوقع في عرض هذه الشاشة',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    details.exceptionAsString(),
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ),
        );
      };
      runApp(const SaatyApp());
    },
    (error, stack) {
      // Prevent uncaught async exceptions from crashing the Android app
    },
  );
}

class SaatyApp extends StatefulWidget {
  const SaatyApp({super.key});

  @override
  State<SaatyApp> createState() => _SaatyAppState();
}

class _SaatyAppState extends State<SaatyApp> {
  final _settingsService = SettingsService();
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  int _tabIndex = 0;
  bool _loading = true;
  bool _unlocked = true;
  List<HealthLog> _healthLogs = [];
  AppSettings _settings = AppSettings();
  List<JournalEntry> _entries = [];
  List<Goal> _goals = [];
  List<CalendarEventItem> _todayCalendarEvents = [];
  String _currentTask = 'العمل على أهم مهمة اليوم';
  String? _currentGoalId;
  int _focusMinutesToday = 0;
  int _pomodorosToday = 0;
  bool _cinemaMode = false;

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    try {
      final settings = await _settingsService.loadSettings();
      final entries = await DatabaseService.instance.getAllEntries();
      final goals = await DatabaseService.instance.getAllGoals();
      final stats = await _settingsService.loadTodayStats();
      final todayKey = formatDateKey(DateTime.now());
      final calEvents =
          await DatabaseService.instance.getCalendarEventsForDate(todayKey);
      final healthLogs = await DatabaseService.instance.getAllHealthLogs();

      if (mounted) {
        setState(() {
          _settings = settings;
          _entries = entries;
          _goals = goals;
          _todayCalendarEvents = calEvents;
          _healthLogs = healthLogs;
          _unlocked = !settings.appLockEnabled;
          _currentGoalId = goals.isNotEmpty ? goals.first.id : null;
          _focusMinutesToday = stats['focusMinutes'] ?? 0;
          _pomodorosToday = stats['pomodoros'] ?? 0;
        });
      }
    } catch (_) {
      // Never block app startup on storage errors
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) _initBackgroundServices();
      });
    });
  }

  Future<void> _initBackgroundServices() async {
    try {
      await NotificationService.instance.initialize(
        onOpenCheckin: (hour) {
          final ctx = _navigatorKey.currentContext;
          if (ctx != null) _openCheckinSheet(ctx, hour: hour);
        },
        onInlineReply: (hour, text) async {
          final entry = JournalEntry(
            id: 'e_${DateTime.now().millisecondsSinceEpoch}',
            date: formatDateKey(DateTime.now()),
            hour: hour,
            text: text,
            category: 'عمل',
            mood: '😊',
          );
          await _saveEntry(entry, celebrateIfFirstToday: false);
        },
      );
      await NotificationService.instance.scheduleHourlyReminders(
        _settings,
        busyHours: _computeBusyHours(_todayCalendarEvents),
      );
    } catch (_) {}

    try {
      final sum = StreakService.compute(
        entries: _entries,
        goals: _goals,
        pomodorosToday: _pomodorosToday,
        bonusXp: _settings.bonusXp,
      );
      await WidgetService.updateHomeWidget(
        entries: _entries,
        focusMinutesToday: _focusMinutesToday,
        streakDays: sum.currentStreak,
        currentTask: _currentTask,
      );
      final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (initialUri != null) _handleWidgetUri(initialUri);
      HomeWidget.widgetClicked.listen((uri) {
        if (uri != null) _handleWidgetUri(uri);
      });
    } catch (_) {}

    // Google Calendar sign-in is triggered only when the user taps Connect in Settings.
  }

  void _handleWidgetUri(Uri uri) {
    if (!mounted) return;
    if (uri.host == 'checkin') {
      final ctx = _navigatorKey.currentContext;
      if (ctx != null) _openCheckinSheet(ctx, hour: DateTime.now().hour);
    } else if (uri.host == 'focus') {
      setState(() => _tabIndex = 0);
    }
  }

  Set<int> _computeBusyHours(List<CalendarEventItem> events) {
    final set = <int>{};
    for (final ev in events) {
      for (int h = ev.startHour; h < ev.endHour; h++) {
        set.add(h);
      }
    }
    return set;
  }

  Future<void> _saveEntry(
    JournalEntry saved, {
    bool celebrateIfFirstToday = true,
  }) async {
    final todayKey = formatDateKey(DateTime.now());
    final hadEntryTodayBefore = _entries.any((e) => e.date == todayKey);

    var entryToStore = saved;
    if (_settings.autoPushToCalendar &&
        GoogleCalendarSyncService.instance.isSignedIn &&
        !saved.syncedToCalendar) {
      final pushed =
          await GoogleCalendarSyncService.instance.pushEntryToCalendar(saved);
      if (pushed) {
        entryToStore = saved.copyWith(syncedToCalendar: true);
      }
    }

    await DatabaseService.instance.upsertEntry(entryToStore);
    if (entryToStore.goalId != null) {
      final gIdx = _goals.indexWhere((g) => g.id == entryToStore.goalId);
      if (gIdx >= 0) {
        final updatedGoal = _goals[gIdx].copyWith(
          loggedHours: _goals[gIdx].loggedHours + 1,
          lastWorkedDate: todayKey,
        );
        await DatabaseService.instance.upsertGoal(updatedGoal);
      }
    }

    final refreshedEntries = await DatabaseService.instance.getAllEntries();
    final refreshedGoals = await DatabaseService.instance.getAllGoals();
    await WidgetService.updateHomeWidget(
      entries: refreshedEntries,
      focusMinutesToday: _focusMinutesToday,
    );

    if (!mounted) return;
    setState(() {
      _entries = refreshedEntries;
      _goals = refreshedGoals;
    });

    // Trigger Duolingo Streak Celebration when user logs first hour today!
    if (celebrateIfFirstToday &&
        !hadEntryTodayBefore &&
        entryToStore.date == todayKey) {
      final summary = StreakService.compute(
        entries: refreshedEntries,
        goals: refreshedGoals,
        pomodorosToday: _pomodorosToday,
        bonusXp: _settings.bonusXp,
      );
      final ctx = _navigatorKey.currentContext;
      if (ctx != null) {
        showDialog(
          context: ctx,
          builder: (_) => StreakCelebrationDialog(
            streakDays: summary.currentStreak,
            xpEarned: 15,
          ),
        );
      }
    }
  }

  void _openCheckinSheet(
    BuildContext context, {
    int? hour,
    JournalEntry? existing,
    String? dateKey,
    String? prefillText,
    String? prefillGoalId,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => CheckinSheet(
        initialHour: hour ?? DateTime.now().hour,
        dateKey: dateKey ?? formatDateKey(DateTime.now()),
        goals: _goals,
        existingEntry: existing,
        prefillText: prefillText,
        prefillGoalId: prefillGoalId,
        onSave: (saved) => _saveEntry(saved),
      ),
    );
  }

  Future<void> _updateSettings(AppSettings updated) async {
    setState(() => _settings = updated);
    await _settingsService.saveSettings(updated);
    await NotificationService.instance.scheduleHourlyReminders(
      updated,
      busyHours: _computeBusyHours(_todayCalendarEvents),
    );
  }

  Future<void> _handleGoogleSignInToggle() async {
    if (GoogleCalendarSyncService.instance.isSignedIn) {
      await GoogleCalendarSyncService.instance.signOut();
      if (mounted) setState(() {});
      _showSnack('تم فصل حساب Google Calendar');
      return;
    }
    final user = await GoogleCalendarSyncService.instance.signIn();
    if (user != null) {
      await _syncCalendarNow();
      _showSnack('تم الربط بحساب ${user.email}');
    } else {
      _showSnack(
        'تعذر تسجيل الدخول — تأكد من إعداد OAuth SHA-1 في Google Cloud',
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> _syncCalendarNow() async {
    final todayKey = formatDateKey(DateTime.now());
    final events = await GoogleCalendarSyncService.instance
        .fetchEventsForDate(DateTime.now());
    await DatabaseService.instance
        .replaceCalendarEventsForDate(todayKey, events);
    await NotificationService.instance.scheduleHourlyReminders(
      _settings,
      busyHours: _computeBusyHours(events),
    );
    if (!mounted) return;
    setState(() => _todayCalendarEvents = events);
    _showSnack('تمت مزامنة ${events.length} موعد من Google Calendar');
  }

  Future<void> _handleCloudSyncNow() async {
    final res = await CloudSyncService.syncWithSupabase(_settings);
    if (res.ok) {
      final refreshed = await DatabaseService.instance.getAllEntries();
      if (mounted) setState(() => _entries = refreshed);
    }
    _showSnack(res.message);
  }

  void _showSnack(String msg) {
    _messengerKey.currentState?.showSnackBar(SnackBar(content: Text(msg)));
  }

  void _openSettingsPage(BuildContext ctx) {
    Navigator.of(ctx).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('الإعدادات والمزامنة')),
          body: SettingsScreen(
            settings: _settings,
            onSettingsChanged: _updateSettings,
            onTestReminder: () => NotificationService.instance
                .showTestReminder(_settings.reminderMode),
            onGoogleSignInToggle: _handleGoogleSignInToggle,
            onSyncCalendarNow: _syncCalendarNow,
            onCloudSyncNow: _handleCloudSyncNow,
            onExportObsidian: () async {
              final sum = StreakService.compute(
                entries: _entries,
                goals: _goals,
                pomodorosToday: _pomodorosToday,
                bonusXp: _settings.bonusXp,
              );
              await ExportService.shareObsidianMarkdown(
                dateKey: formatDateKey(DateTime.now()),
                entries: _entries,
                goals: _goals,
                streakDays: sum.currentStreak,
              );
            },
            onPublishNotion: () async {
              final res = await NotionService.publishDayToNotion(
                settings: _settings,
                dateKey: formatDateKey(DateTime.now()),
                entries: _entries,
              );
              _showSnack(res.message);
            },
            onOpenPro: () {
              Navigator.of(ctx).push(
                MaterialPageRoute(builder: (_) => const ProScreen()),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final seedColor = switch (_settings.themeColorKey) {
      'indigo' => const Color(0xFF4F46E5),
      'ocean' => const Color(0xFF0284C7),
      'sunset' => const Color(0xFFEA580C),
      _ => const Color(0xFF0F766E),
    };
    final lightScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.dark,
    );

    final streakSummary = StreakService.compute(
      entries: _entries,
      goals: _goals,
      pomodorosToday: _pomodorosToday,
      bonusXp: _settings.bonusXp,
    );

    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      title: 'ساعتي',
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: _settings.darkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        scaffoldBackgroundColor: const Color(0xFFF8F7F4),
        textTheme: GoogleFonts.cairoTextTheme(ThemeData.light().textTheme),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkScheme.copyWith(surface: const Color(0xFF1E293B)),
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        textTheme: GoogleFonts.cairoTextTheme(ThemeData.dark().textTheme),
        cardTheme: CardThemeData(
          elevation: 0,
          color: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      home: _loading
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : (_settings.appLockEnabled && !_unlocked)
              ? LockScreen(
                  expectedPin: _settings.appPin,
                  onUnlocked: () => setState(() => _unlocked = true),
                )
              : !_settings.onboardingDone
                  ? OnboardingScreen(
                  initialSettings: _settings,
                  onCompleted: _updateSettings,
                )
              : Builder(
              builder: (ctx) => Scaffold(
                backgroundColor: _cinemaMode ? const Color(0xFF0B1120) : null,
                appBar: _cinemaMode ? null : AppBar(
                  title: const Text(
                    'ساعتي',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  actions: [
                    // Duolingo-style Flame Streak Pill in AppBar
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _tabIndex = 2),
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF9600).withOpacity(0.16),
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
                              '${streakSummary.currentStreak}',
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
                    IconButton(
                      tooltip: 'سجّل الساعة الحالية',
                      onPressed: () =>
                          _openCheckinSheet(ctx, hour: DateTime.now().hour),
                      icon: const Icon(Icons.add_circle_outline),
                    ),

                    IconButton(
                      tooltip: 'الإعدادات',
                      onPressed: () => _openSettingsPage(ctx),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ],
                ),
                body: LayoutBuilder(
                  builder: (context, constraints) {
                    // Auto-activate Wear OS watch interface on smartwatch screens
                    if (constraints.maxWidth < 300 && constraints.maxHeight < 340) {
                      return WatchScreen(
                        focusMinutes: _settings.focusMinutes,
                        streakDays: streakSummary.currentStreak,
                        goals: _goals,
                        onQuickLog: (entry) => _saveEntry(entry),
                      );
                    }
                    final isWide = constraints.maxWidth >= 800;
                    final content = IndexedStack(
                  index: _tabIndex,
                  children: [
                    HomeScreen(
                      settings: _settings,
                      entries: _entries,
                      goals: _goals,
                      todayCalendarEvents: _todayCalendarEvents,
                      currentTask: _currentTask,
                      currentGoalId: _currentGoalId,
                      focusMinutesToday: _focusMinutesToday,
                      pomodorosToday: _pomodorosToday,
                      onTaskChanged: (t) => setState(() => _currentTask = t),
                      onGoalChanged: (gId) =>
                          setState(() => _currentGoalId = gId),
                      onStatsUpdated: (addMin, completedPomo) async {
                        setState(() {
                          _focusMinutesToday += addMin;
                          if (completedPomo) _pomodorosToday += 1;
                        });
                        await _settingsService.saveTodayStats(
                          _focusMinutesToday,
                          _pomodorosToday,
                        );
                        await WidgetService.updateHomeWidget(
                          entries: _entries,
                          focusMinutesToday: _focusMinutesToday,
                        );
                      },
                      onOpenCheckin: ({hour, prefillText, prefillGoalId}) =>
                          _openCheckinSheet(
                        ctx,
                        hour: hour,
                        prefillText: prefillText,
                        prefillGoalId: prefillGoalId,
                      ),
                      onTestReminder: () => NotificationService.instance
                          .showTestReminder(_settings.reminderMode),
                      onOpenFocusRooms: () {
                        Navigator.of(ctx).push(
                          MaterialPageRoute(
                            builder: (_) => FocusRoomsScreen(
                              userName: _settings.displayName,
                              userAvatar: _settings.avatarEmoji,
                              onCompleteRoomSessionXp: (xp) {
                                _updateSettings(
                                  _settings.copyWith(
                                    bonusXp: _settings.bonusXp + xp,
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      },
                      onOpenHealthCoach: () {
                        Navigator.of(ctx).push(
                          MaterialPageRoute(
                            builder: (_) => HealthCoachScreen(
                              entries: _entries,
                              goals: _goals,
                              healthLogs: _healthLogs,
                              onSaveHealthLog: (log) async {
                                await DatabaseService.instance
                                    .upsertHealthLog(log);
                                final refreshed = await DatabaseService.instance
                                    .getAllHealthLogs();
                                if (mounted) {
                                  setState(() => _healthLogs = refreshed);
                                }
                              },
                            ),
                          ),
                        );
                      },
                      onOpenWatchMode: () {
                        Navigator.of(ctx).push(
                          MaterialPageRoute(
                            builder: (_) => WatchScreen(
                              focusMinutes: _settings.focusMinutes,
                              streakDays: streakSummary.currentStreak,
                              goals: _goals,
                              onQuickLog: (entry) => _saveEntry(entry),
                              onExitWatchPreview: () => Navigator.of(ctx).pop(),
                            ),
                          ),
                        );
                      },
                      onOpenSummary: () {
                        Navigator.of(ctx).push(
                          MaterialPageRoute(
                            builder: (_) => SummaryDashboardScreen(
                              entries: _entries,
                              goals: _goals,
                              streakDays: streakSummary.currentStreak,
                              focusMinutesToday: _focusMinutesToday,
                              mascotAccessory: _settings.mascotAccessory,
                            ),
                          ),
                        );
                      },
                      onOpenShop: () {
                        Navigator.of(ctx).push(
                          MaterialPageRoute(
                            builder: (_) => ShopScreen(
                              availableXp: streakSummary.totalXp,
                              settings: _settings,
                              onUpdateSettings: _updateSettings,
                            ),
                          ),
                        );
                      },
                      onCinemaModeChanged: (active) => setState(() => _cinemaMode = active),
                      onOpenZen: () {
                        Navigator.of(ctx).push(
                          MaterialPageRoute(
                            builder: (_) => ZenTimerScreen(
                              initialMinutes: _settings.focusMinutes,
                              currentTask: _currentTask,
                              mascotAccessory: _settings.mascotAccessory,
                              onSessionCompleted: () async {
                                setState(() {
                                  _focusMinutesToday += _settings.focusMinutes;
                                  _pomodorosToday += 1;
                                });
                                await _settingsService.saveTodayStats(
                                  _focusMinutesToday,
                                  _pomodorosToday,
                                );
                              },
                            ),
                          ),
                        );
                      },
                    ),
                    JournalScreen(
                      settings: _settings,
                      entries: _entries,
                      goals: _goals,
                      todayCalendarEvents: _todayCalendarEvents,
                      onOpenCheckin: ({hour, existing, dateKey}) =>
                          _openCheckinSheet(
                        ctx,
                        hour: hour,
                        existing: existing,
                        dateKey: dateKey,
                      ),
                      onDeleteEntry: (id) async {
                        await DatabaseService.instance.deleteEntry(id);
                        final refreshed =
                            await DatabaseService.instance.getAllEntries();
                        await WidgetService.updateHomeWidget(
                          entries: refreshed,
                          focusMinutesToday: _focusMinutesToday,
                        );
                        if (mounted) setState(() => _entries = refreshed);
                      },
                      onSyncEntryToCalendar: (entry) async {
                        final ok = await GoogleCalendarSyncService.instance
                            .pushEntryToCalendar(entry);
                        if (ok) {
                          await DatabaseService.instance.upsertEntry(
                            entry.copyWith(syncedToCalendar: true),
                          );
                          final refreshed =
                              await DatabaseService.instance.getAllEntries();
                          if (mounted) setState(() => _entries = refreshed);
                          _showSnack('تمت الإضافة إلى Google Calendar ✓');
                        }
                      },
                    ),
                    StreaksScreen(
                      summary: streakSummary,
                      settings: _settings,
                      totalLoggedHours: _entries.length,
                      onClaimChestXp: (xp) {
                        _updateSettings(
                          _settings.copyWith(bonusXp: _settings.bonusXp + xp),
                        );
                      },
                    ),
                    InsightsScreen(
                      entries: _entries,
                      goals: _goals,
                      healthLogs: _healthLogs,
                      settings: _settings,
                      onFocusStaleGoal: (goal) {
                        setState(() {
                          _currentTask = goal.title;
                          _currentGoalId = goal.id;
                          _tabIndex = 0;
                        });
                      },
                      onApplyAdaptivePomodoro: (fMin, bMin) {
                        _updateSettings(
                          _settings.copyWith(
                            focusMinutes: fMin,
                            shortBreakMinutes: bMin,
                          ),
                        );
                        _showSnack(
                          'تم تعديل البومودورو تلقائياً: $fMin د تركيز / $bMin د راحة ✓',
                        );
                      },
                    ),
                    GoalsScreen(
                      goals: _goals,
                      onSaveGoal: (goal) async {
                        await DatabaseService.instance.upsertGoal(goal);
                        final refreshed =
                            await DatabaseService.instance.getAllGoals();
                        if (mounted) setState(() => _goals = refreshed);
                      },
                      onDeleteGoal: (id) async {
                        await DatabaseService.instance.deleteGoal(id);
                        final refreshed =
                            await DatabaseService.instance.getAllGoals();
                        if (mounted) {
                          setState(() {
                            _goals = refreshed;
                            if (_currentGoalId == id) _currentGoalId = null;
                          });
                        }
                      },
                      onToggleMilestone: (goalId, mId, done) async {
                        final idx = _goals.indexWhere((g) => g.id == goalId);
                        if (idx < 0) return;
                        final updatedMs = _goals[idx]
                            .milestones
                            .map((m) =>
                                m.id == mId ? m.copyWith(done: done) : m)
                            .toList();
                        await DatabaseService.instance.upsertGoal(
                          _goals[idx].copyWith(
                            milestones: updatedMs,
                            lastWorkedDate: formatDateKey(DateTime.now()),
                          ),
                        );
                        final refreshed =
                            await DatabaseService.instance.getAllGoals();
                        if (mounted) setState(() => _goals = refreshed);
                      },
                      onAddHour: (goalId) async {
                        final idx = _goals.indexWhere((g) => g.id == goalId);
                        if (idx < 0) return;
                        await DatabaseService.instance.upsertGoal(
                          _goals[idx].copyWith(
                            loggedHours: _goals[idx].loggedHours + 1,
                            lastWorkedDate: formatDateKey(DateTime.now()),
                          ),
                        );
                        final refreshed =
                            await DatabaseService.instance.getAllGoals();
                        if (mounted) setState(() => _goals = refreshed);
                      },
                      onFocusGoal: (goal) {
                        setState(() {
                          _currentTask = goal.title;
                          _currentGoalId = goal.id;
                          _tabIndex = 0;
                        });
                      },
                    ),
                  ],
                );
                    if (!isWide) return content;
                    return Row(
                      children: [
                        NavigationRail(
                          selectedIndex: _tabIndex,
                          onDestinationSelected: (i) =>
                              setState(() => _tabIndex = i),
                          labelType: NavigationRailLabelType.all,
                          destinations: const [
                            NavigationRailDestination(
                              icon: Icon(Icons.home_outlined),
                              selectedIcon: Icon(Icons.home),
                              label: Text('الرئيسية'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.menu_book_outlined),
                              selectedIcon: Icon(Icons.menu_book),
                              label: Text('الجورنال'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.local_fire_department_outlined),
                              selectedIcon: Icon(Icons.local_fire_department_rounded),
                              label: Text('السلسلة'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.bar_chart_outlined),
                              selectedIcon: Icon(Icons.bar_chart_rounded),
                              label: Text('الإحصائيات'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.flag_outlined),
                              selectedIcon: Icon(Icons.flag),
                              label: Text('الأهداف'),
                            ),
                          ],
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 760),
                              child: content,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                bottomNavigationBar: (_cinemaMode || MediaQuery.of(ctx).size.width >= 800)
                    ? null
                    : NavigationBar(
                  selectedIndex: _tabIndex,
                  onDestinationSelected: (i) { HapticFeedback.selectionClick(); setState(() => _tabIndex = i); },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home),
                      label: 'الرئيسية',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.menu_book_outlined),
                      selectedIcon: Icon(Icons.menu_book),
                      label: 'الجورنال',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.local_fire_department_outlined),
                      selectedIcon: Icon(Icons.local_fire_department_rounded),
                      label: 'السلسلة',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.bar_chart_outlined),
                      selectedIcon: Icon(Icons.bar_chart_rounded),
                      label: 'الإحصائيات',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.flag_outlined),
                      selectedIcon: Icon(Icons.flag),
                      label: 'الأهداف',
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
