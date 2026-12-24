import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../platform/platform.dart';
import '../screens/focus_rooms_screen.dart';
import '../screens/onboarding_screen.dart';
import '../services/clerk_auth_service.dart';
import '../state/app_controller.dart';
import '../widgets/clerk_session_bridge.dart';
import 'app_deep_link_router.dart';
import 'auth_bootstrap_controller.dart';
import 'main_shell.dart';

typedef ClerkHostBuilder = Widget Function(
  BuildContext context,
  ClerkAuthConfig config,
  Widget child,
);

/// Root application widget wiring [AppController], [AuthBootstrapController],
/// [AppDeepLinkRouter], lifecycle observers, and theme configuration.
///
/// The [MaterialApp] subtree is wrapped in a [KeyedSubtree] with a stable
/// [GlobalKey] so mounting [ClerkAuth] when connectivity returns (offline →
/// online) never resets active routes, open dialogs, or timer countdown state.
class SaatyApp extends StatefulWidget {
  const SaatyApp({
    super.key,
    this.dependencies,
    this.controller,
    this.authBootstrap,
    this.deepLinkRouter,
    this.clerkHostBuilder,
    this.homeOverride,
    this.autoInitController = true,
    this.attachPlatformLinks = true,
  });

  final AppDependencies? dependencies;
  final AppController? controller;
  final AuthBootstrapController? authBootstrap;
  final AppDeepLinkRouter? deepLinkRouter;
  final ClerkHostBuilder? clerkHostBuilder;
  final Widget? homeOverride;
  final bool autoInitController;
  final bool attachPlatformLinks;

  @override
  State<SaatyApp> createState() => _SaatyAppState();
}

class _SaatyAppState extends State<SaatyApp> with WidgetsBindingObserver {
  final GlobalKey _appSubtreeKey = GlobalKey(debugLabel: 'saaty_material_app');

  late final AppController _controller;
  late final bool _ownsController;
  late final AppDeepLinkRouter _deepLinkRouter;
  late final bool _ownsDeepLinkRouter;
  late final AuthBootstrapController _authBootstrap;
  late final bool _ownsAuthBootstrap;
  VoidCallback? _registeredRetryCallback;

  Color _seedColorForKey(String key) => switch (key) {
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

  /// An installer or an upgrade asked a tray-hidden instance to leave.
  void _quitFromDeepLink() {
    unawaited(_controller.desktopShell.quit());
  }

  bool _openFocusRoomByCode(String code) {
    final nav = _controller.navigatorKey.currentState;
    if (nav == null) return false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final currentNav = _controller.navigatorKey.currentState;
      if (currentNav == null) return;
      final c = _controller;
      currentNav.push(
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
    });
    return true;
  }

  void _onControllerChanged() {
    final c = _controller;
    _deepLinkRouter.updateNavigationGate(
      loading: c.loading,
      onboardingDone: c.settings.onboardingDone,
      isLocked: c.lockActive && !c.unlocked,
    );
    if (_deepLinkRouter.canOpenRoom && _deepLinkRouter.pendingRoomCode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _deepLinkRouter.flushPendingRoom();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.dependencies != null) {
      AppDependencies.current = widget.dependencies!;
    }
    WidgetsBinding.instance.addObserver(this);

    _ownsDeepLinkRouter = widget.deepLinkRouter == null;
    _deepLinkRouter = widget.deepLinkRouter ??
        AppDeepLinkRouter(
          onOpenRoom: _openFocusRoomByCode,
          onQuitRequested: _quitFromDeepLink,
        );

    _ownsAuthBootstrap = widget.authBootstrap == null;
    _authBootstrap = widget.authBootstrap ??
        AuthBootstrapController.fromEnvironment(
          deepLinkStream: _deepLinkRouter.oauthCallbackStream,
        );

    _ownsController = widget.controller == null;
    _controller =
        widget.controller ?? AppController(dependencies: widget.dependencies);
    _controller.addListener(_onControllerChanged);

    if (widget.autoInitController) {
      // Only the settings and the lock/onboarding destination block the first
      // frame; the rows load behind the shell.
      _controller.init(awaitContent: false);
    } else {
      _onControllerChanged();
    }

    if (widget.attachPlatformLinks) {
      final appLinks = AppLinks();
      unawaited(
        _deepLinkRouter.attachLinkSource(
          getInitialLink: appLinks.getInitialLink,
          uriStream: appLinks.uriLinkStream,
        ),
      );
    }

    _registeredRetryCallback = _authBootstrap.retryNow;
    ClerkAuthService.instance.onRetryConnection = _registeredRetryCallback;
    unawaited(_authBootstrap.probeConnectivity());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _controller.lockNow();
      if (!_controller.activeTimerRunning) {
        _controller.rescheduleRemindersNow();
      }
    } else if (state == AppLifecycleState.resumed) {
      // A restore from the tray or a return to the app is a refocus: the
      // coordinator decides whether it is worth a round-trip (#35).
      unawaited(_controller.notifyWindowFocused());
      unawaited(_controller.importPendingOverlayEntries());
      if (!_authBootstrap.isOnline) {
        unawaited(_authBootstrap.probeConnectivity());
      }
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
    if (identical(
      ClerkAuthService.instance.onRetryConnection,
      _registeredRetryCallback,
    )) {
      ClerkAuthService.instance.onRetryConnection = null;
    }
    _controller.removeListener(_onControllerChanged);
    if (_ownsAuthBootstrap) {
      _authBootstrap.dispose();
    }
    if (_ownsDeepLinkRouter) {
      _deepLinkRouter.dispose();
    }
    unawaited(_controller.dependencies.keepAwake.disable());
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, _authBootstrap]),
      builder: (context, _) {
        final c = _controller;
        final seedColor = _seedColorForKey(c.settings.themeColorKey);
        final lightScheme = ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.light,
        );
        final darkScheme = ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.dark,
        );

        final home = widget.homeOverride ??
            (c.loading
                ? const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  )
                : !c.settings.onboardingDone
                    ? OnboardingScreen(
                        initialSettings: c.settings,
                        onCompleted: c.updateSettings,
                      )
                    : MainShell(controller: c));

        final app = KeyedSubtree(
          key: _appSubtreeKey,
          child: MaterialApp(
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
            home: home,
          ),
        );

        final clerkConfig = _authBootstrap.config;
        if (clerkConfig == null || !_authBootstrap.shouldMountClerk) {
          return app;
        }
        final hostBuilder = widget.clerkHostBuilder;
        if (hostBuilder != null) {
          return hostBuilder(context, clerkConfig, app);
        }
        return ClerkAuth(
          config: clerkConfig,
          child: app,
        );
      },
    );
  }
}
