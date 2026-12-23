import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:app_links/app_links.dart';
import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'models/app_models.dart';
import 'platform/platform.dart';
import 'screens/goals_screen.dart';
import 'screens/home_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/pro_screen.dart';
import 'screens/settings_screen.dart';
import 'services/app_log.dart';
import 'services/export_service.dart';
import 'services/haptic_service.dart';
import 'services/notion_service.dart';
import 'screens/streaks_screen.dart';
import 'screens/focus_rooms_screen.dart';
import 'screens/health_coach_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/watch_screen.dart';
import 'screens/summary_dashboard_screen.dart';
import 'screens/shop_screen.dart';
import 'screens/zen_timer_screen.dart';
import 'services/notification_service.dart';
import 'services/clerk_auth_service.dart';
import 'services/update_check_service.dart';
import 'state/app_controller.dart';
import 'widgets/app_tour_overlay.dart';
import 'widgets/clerk_session_bridge.dart';

const String _kSentryDsn = String.fromEnvironment(
  'SENTRY_DSN',
  defaultValue: '',
);

void _configureErrorUi() {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    logError('flutterError', details.exception, details.stack);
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
}

Future<void> main() async {
  AppDependencies.current = AppDependencies.forCapabilities(
    PlatformCapabilities.current(),
  );
  if (_kSentryDsn.trim().isNotEmpty) {
    await SentryFlutter.init(
      (options) {
        options.dsn = _kSentryDsn.trim();
        options.tracesSampleRate = 0.1;
        options.release = 'saaty_journal@$kCurrentAppVersion+$kCurrentAppBuild';
        options.environment = kReleaseMode ? 'production' : 'development';
      },
      appRunner: () {
        sentryEnabled = true;
        _configureErrorUi();
        runApp(const SaatyApp());
      },
    );
    return;
  }

  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();
      _configureErrorUi();
      runApp(const SaatyApp());
    },
    (error, stack) {
      logError('uncaughtAsync', error, stack);
    },
  );
}

class SaatyApp extends StatefulWidget {
  const SaatyApp({super.key, this.dependencies});

  final AppDependencies? dependencies;

  @override
  State<SaatyApp> createState() => _SaatyAppState();
}

class _SaatyAppState extends State<SaatyApp> with WidgetsBindingObserver {
  late final AppController _controller;
  final AppLinks _appLinks = AppLinks();
  StreamController<Uri?>? _clerkDeepLinks;
  StreamSubscription<Uri>? _appLinksSub;
  ClerkAuthConfig? _clerkConfig;
  bool _clerkOnline = false;
  bool _probingClerk = false;
  String? _pendingRoomCode;

  /// OAuth redirect URI for Google/GitHub sign-in. It matches the AndroidManifest
  /// intent filter and the Clerk allowlist: saaty://oauth-callback
  static const String _oauthRedirect = 'saaty://oauth-callback';

  static Uri? _clerkOAuthRedirect(
    BuildContext context,
    clerk.Strategy strategy,
  ) {
    if (strategy.isOauth) {
      return Uri.parse(_oauthRedirect);
    }
    return null;
  }

  static bool _isOAuthCallback(Uri? uri) =>
      uri != null && uri.scheme == 'saaty' && uri.host == 'oauth-callback';

  static String? _extractFocusRoomCode(Uri? uri) {
    if (uri == null || uri.scheme != 'saaty' || uri.host != 'room') return null;
    if (uri.pathSegments.isNotEmpty) {
      final seg = uri.pathSegments.first.trim();
      if (seg.isNotEmpty) return seg;
    }
    final q = uri.queryParameters['code']?.trim() ?? '';
    return q.isNotEmpty ? q : null;
  }

  void _openFocusRoomByCode(String code) {
    final nav = _controller.navigatorKey.currentState;
    if (nav == null || _controller.loading) {
      _pendingRoomCode = code;
      return;
    }
    _pendingRoomCode = null;
    final c = _controller;
    nav.push(
      MaterialPageRoute(
        builder: (_) => FocusRoomsScreen(
          settings: c.settings,
          userName: c.settings.displayName,
          userAvatar: c.settings.avatarEmoji,
          initialRoomCode: code,
          onCompleteRoomSessionXp: (xp) {
            c.claimBonusXp(xp);
          },
        ),
      ),
    );
  }

  void _handleIncomingUri(Uri? uri) {
    if (uri == null) return;
    if (_isOAuthCallback(uri)) {
      _clerkDeepLinks?.add(uri);
      return;
    }
    final roomCode = _extractFocusRoomCode(uri);
    if (roomCode != null) {
      _openFocusRoomByCode(roomCode);
    }
  }

  /// Collects deep links (`saaty://oauth-callback` for Clerk and
  /// `saaty://room/<code>` for direct Focus Room invites) both on cold start
  /// and while the app is running.
  void _initAppDeepLinks() {
    if (ClerkAuthService.isConfigured) {
      final ctrl = StreamController<Uri?>.broadcast();
      _clerkDeepLinks = ctrl;
      _clerkConfig = ClerkAuthConfig(
        publishableKey: ClerkAuthService.publishableKey,
        redirectionGenerator: _clerkOAuthRedirect,
        deepLinkStream: ctrl.stream,
      );
    }

    Future<void> listen() async {
      try {
        final initial = await _appLinks.getInitialLink();
        _handleIncomingUri(initial);
      } catch (_) {}
      _appLinksSub = _appLinks.uriLinkStream.listen(
        _handleIncomingUri,
        onError: (_) {},
      );
    }

    listen();
  }

  @override
  void initState() {
    super.initState();
    if (widget.dependencies != null) {
      AppDependencies.current = widget.dependencies!;
    }
    WidgetsBinding.instance.addObserver(this);
    _controller = AppController(dependencies: widget.dependencies);
    _controller.addListener(_onControllerChanged);
    _controller.init();
    _initAppDeepLinks();
    ClerkAuthService.instance.onRetryConnection = _probeClerkConnectivity;
    unawaited(_probeClerkConnectivity());
  }

  /// Checks fast DNS reachability without blocking app startup.
  /// Only mounts [ClerkAuth] when online so the app opens instantly offline.
  Future<void> _probeClerkConnectivity() async {
    if (_clerkConfig == null || _clerkOnline || _probingClerk) return;
    _probingClerk = true;
    try {
      final res = await InternetAddress.lookup('clerk.com')
          .timeout(const Duration(seconds: 2));
      if (res.isNotEmpty && res.first.rawAddress.isNotEmpty && mounted) {
        setState(() => _clerkOnline = true);
      }
    } catch (_) {
      // Offline — stay unblocked and let the user use Saaty locally.
    } finally {
      _probingClerk = false;
    }
  }

  void _onControllerChanged() {
    if (!_controller.loading && _pendingRoomCode != null) {
      final code = _pendingRoomCode!;
      _pendingRoomCode = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openFocusRoomByCode(code);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Lock the app when the user leaves it or turns the screen off.
    if (state == AppLifecycleState.paused) {
      _controller.lockNow();
      if (!_controller.activeTimerRunning) {
        _controller.rescheduleRemindersNow();
      }
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_controller.importPendingOverlayEntries());
      if (!_clerkOnline) unawaited(_probeClerkConnectivity());
      if (!_controller.activeTimerRunning) {
        _controller.suppressHourlyUntil(
          DateTime.now().add(const Duration(minutes: 65)),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _appLinksSub?.cancel();
    _clerkDeepLinks?.close();
    _controller.removeListener(_onControllerChanged);
    unawaited(_controller.dependencies.keepAwake.disable());
    _controller.dispose();
    super.dispose();
  }

  void _openSettingsPage(BuildContext ctx) {
    final c = _controller;
    Navigator.of(ctx).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('الإعدادات والمزامنة')),
          body: ListenableBuilder(
            listenable: c,
            builder: (context, _) => SettingsScreen(
              settings: c.settings,
              onSettingsChanged: (s) async {
                await c.updateSettings(s);
              },
              onTestReminder: () => NotificationService.instance
                  .showTestReminder(c.settings.reminderMode, soundKey: c.settings.notificationSoundKey),
              onTestRecap: () => NotificationService.instance.showTestRecap(soundKey: c.settings.notificationSoundKey),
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
                final opened = await ExportService.sendToObsidian(
                  dateKey: formatDateKey(DateTime.now()),
                  entries: c.entries,
                  goals: c.goals,
                  streakDays: sum.currentStreak,
                );
                c.showSnack(
                  opened
                      ? 'تم فتح يوميات اليوم في Obsidian ✓'
                      : 'تم تجهيز ملف Markdown لمشاركته مع Obsidian',
                );
              },
              onOpenPro: () {
                Navigator.of(ctx).push(
                  MaterialPageRoute(builder: (_) => const ProScreen()),
                );
              },
              onRescheduleReminders: c.rescheduleRemindersNow,
              onClearLocalData: ({required bool onboardingDone}) =>
                  c.resetLocalData(
                onboardingDone: onboardingDone,
                keepSyncUserId: ClerkAuthService.instance.userId,
              ),
              onResetCloudAccount: c.resetCloudAccount,
              onBackupRestored: c.reloadFromDatabase,
              onCheckForUpdate: () => c.checkForAppUpdate(force: true),
              onReplayTour: () {
                Navigator.of(ctx).pop();
                c.updateSettings(c.settings.copyWith(tourDone: false));
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final c = _controller;
        final seedColor = switch (c.settings.themeColorKey) {
          'indigo' => const Color(0xFF4F46E5),
          'ocean' => const Color(0xFF0284C7),
          'sunset' => const Color(0xFFEA580C),
          'crimson' => const Color(0xFFDC2626),
          'forest' => const Color(0xFF15803D),
          'rose' => const Color(0xFFDB2777),
          'amber' => const Color(0xFFD97706),
          'midnight' => const Color(0xFF1E3A8A),
          'royal' => const Color(0xFF7E22CE),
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
        final streakSummary = c.streakSummary;
        final cinemaMode = c.cinemaMode;

        final app = MaterialApp(
          navigatorKey: c.navigatorKey,
          scaffoldMessengerKey: c.messengerKey,
          debugShowCheckedModeBanner: false,
          builder: (context, child) => ClerkSessionBridge(
            onUserIdChanged: c.handleClerkUserChanged,
            child: child ?? const SizedBox.shrink(),
          ),
          title: 'ساعتي',
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          themeMode: c.settings.darkMode ? ThemeMode.dark : ThemeMode.light,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: lightScheme,
            scaffoldBackgroundColor: const Color(0xFFF8F7F4),
            fontFamily: 'Cairo',
            cardTheme: CardThemeData(
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            colorScheme: darkScheme.copyWith(surface: const Color(0xFF1E293B)),
            scaffoldBackgroundColor: const Color(0xFF0F172A),
            fontFamily: 'Cairo',
            cardTheme: CardThemeData(
              elevation: 0,
              color: const Color(0xFF1E293B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
          ),
          home: c.loading
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : !c.settings.onboardingDone
                  ? OnboardingScreen(
                      initialSettings: c.settings,
                      onCompleted: c.updateSettings,
                    )
                  : Builder(
                          builder: (ctx) => Stack(
                            children: [
                              Scaffold(
                            backgroundColor: cinemaMode ? const Color(0xFF0B1120) : null,
                            appBar: cinemaMode
                                ? null
                                : AppBar(
                                    title: const Text(
                                      'ساعتي',
                                      style: TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                    actions: [
                                      InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () => c.setTab(2),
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
                                        onPressed: () => _openSettingsPage(ctx),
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
                                final content = IndexedStack(
                                  index: c.tabIndex,
                                  children: [
                                    HomeScreen(
                                      settings: c.settings,
                                      entries: c.entries,
                                      goals: c.goals,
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
                                      onRecordPomodoroSession: c.recordPomodoroSession,
                                      onStatsUpdated: (addMin, completedPomo) =>
                                          c.addFocusStats(addMin, completedPomo),
                                      onOpenCheckin: ({
                                        hour,
                                        prefillText,
                                        prefillGoalId,
                                      }) =>
                                          c.openCheckinSheet(
                                        ctx,
                                        hour: hour,
                                        prefillText: prefillText,
                                        prefillGoalId: prefillGoalId,
                                      ),
                                      onTestReminder: () => NotificationService
                                          .instance
                                          .showTestReminder(c.settings.reminderMode, soundKey: c.settings.notificationSoundKey),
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
                                                    focusMinutes: c.settings.focusMinutes,
                                                    streakDays: streakSummary.currentStreak,
                                                    goals: c.goals,
                                                    onQuickLog: (entry) => c.saveEntry(entry),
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
                                              startHour:
                                                  c.settings.startHour,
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
                                                availableXp: (c.streakSummary.totalXp -
                                                        c.settings.spentXp)
                                                    .clamp(0, 10000000),
                                                settings: c.settings,
                                                onUpdateSettings: c.updateSettings,
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                      onCinemaModeChanged: c.setCinemaMode,
                                      autoStartPomodoroSignal: c.autoStartPomodoroSignal,
                                      onMinimizeTimer: c.minimizeTimer,
                                      onUpdateFloatingTimer: c.updateFloatingTimer,
                                      availableUpdate: c.availableUpdate,
                                      onDismissUpdate: c.dismissUpdateBanner,
                                      onOpenZen: () {
                                        Navigator.of(ctx).push(
                                          MaterialPageRoute(
                                            builder: (_) => ZenTimerScreen(
                                              initialMinutes:
                                                  c.settings.focusMinutes,
                                              currentTask: c.currentTask,
                                              mascotAccessory:
                                                  c.settings.mascotAccessory,
                                              onSessionCompleted: () async {
                                                await c.recordPomodoroSession(
                                                  durationMinutes:
                                                      c.settings.focusMinutes,
                                                  goalId: c.currentGoalId,
                                                  milestoneId:
                                                      c.currentMilestoneId,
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
                                      onOpenCheckin: ({
                                        hour,
                                        existing,
                                        dateKey,
                                        prefillText,
                                      }) =>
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
                                      isActive: c.tabIndex == 2,
                                      onClaimChestXp: (xp) {
                                        c.claimBonusXp(xp);
                                      },
                                      onOpenShop: () {
                                        Navigator.of(ctx).push(
                                          MaterialPageRoute(
                                            builder: (_) => ListenableBuilder(
                                              listenable: c,
                                              builder: (_, __) => ShopScreen(
                                                availableXp: (c.streakSummary.totalXp -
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
                                              mascotAccessory: c.settings.mascotAccessory,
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
                                    ),
                                  ],
                                );
                                if (!isWide) return content;
                                return Row(
                                  children: [
                                    NavigationRail(
                                      selectedIndex: c.tabIndex,
                                      onDestinationSelected: (i) {
                                        HapticService.select();
                                        c.setTab(i);
                                      },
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
                                          icon: Icon(
                                              Icons.local_fire_department_outlined),
                                          selectedIcon: Icon(
                                              Icons.local_fire_department_rounded),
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
                                          constraints:
                                              const BoxConstraints(maxWidth: 760),
                                          child: content,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            bottomNavigationBar: (cinemaMode ||
                                    MediaQuery.of(ctx).size.width >= 800)
                                ? null
                                : NavigationBar(
                                    selectedIndex: c.tabIndex,
                                    onDestinationSelected: (i) {
                                      HapticService.select();
                                      c.setTab(i);
                                    },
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
                                        icon: Icon(
                                            Icons.local_fire_department_outlined),
                                        selectedIcon: Icon(
                                            Icons.local_fire_department_rounded),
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
                              if (c.activeTimerRunning &&
                                  c.timerMinimized &&
                                  !cinemaMode)
                                Positioned(
                                  left: 16,
                                  right: 16,
                                  bottom: MediaQuery.of(ctx).size.width >= 800
                                      ? 18
                                      : 92,
                                  child: Material(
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
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color: const Color(0xFF14B8A6)
                                                .withOpacity(0.55),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 34,
                                              height: 34,
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF14B8A6)
                                                    .withOpacity(0.18),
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
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    c.activeTimerPhaseLabel
                                                            .isNotEmpty
                                                        ? c.activeTimerPhaseLabel
                                                        : 'تركيز',
                                                    style: const TextStyle(
                                                      color: Color(0xFF5EEAD4),
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  Text(
                                                    c.activeTimerTaskLabel
                                                            .isNotEmpty
                                                        ? c.activeTimerTaskLabel
                                                        : 'جلسة تركيز جارية',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF14B8A6),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              child: ValueListenableBuilder<int>(
                                                valueListenable:
                                                    c.floatingTimerRemainingSec,
                                                builder: (_, remSec, __) => Text(
                                                  '${(remSec ~/ 60).toString().padLeft(2, '0')}:${(remSec % 60).toString().padLeft(2, '0')}',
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
                                  ),
                                ),
                              if (!c.settings.tourDone && !cinemaMode && !(c.lockActive && !c.unlocked))
                                AppTourOverlay(
                                  onSwitchTab: c.setTab,
                                  onFinished: () => c.updateSettings(
                                    c.settings.copyWith(tourDone: true),
                                  ),
                                ),
                              if (c.lockActive && !c.unlocked)
                                Positioned.fill(
                                  child: LockScreen(
                                    expectedPinHash: c.settings.pinHash,
                                    onUnlocked: c.markUnlocked,
                                  ),
                                ),
                            ],
                          ),
                        ),
        );

        final clerkConfig = _clerkConfig;
        if (clerkConfig == null || !_clerkOnline) return app;
        return ClerkAuth(
          config: clerkConfig,
          child: app,
        );
      },
    );
  }
}
