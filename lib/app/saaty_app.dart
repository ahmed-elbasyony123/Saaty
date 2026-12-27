import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../platform/platform.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import '../screens/focus_rooms_screen.dart';
import '../screens/mini_mode/mini_mode_host.dart';
import '../screens/onboarding_screen.dart';
import '../services/clerk_auth_service.dart';
import '../state/app_controller.dart';
import '../widgets/clerk_session_bridge.dart';
import '../widgets/desktop/desktop_title_bar.dart';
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
          // The widget's own taps land on the same handler the HomeWidget
          // launch intents use, so both paths behave identically (#168).
          onOpenFocus: ({required bool start}) => _controller.handleWidgetUri(
            Uri.parse(start ? 'saaty://focus/start' : 'saaty://focus'),
          ),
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
      // Coming back is a read: a repeating subtask whose period came round
      // while the app was in the background reopens here (#102).
      unawaited(_controller.reopenDueMilestones());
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
        // One source of truth for colour: the shell reads the palette from the
        // active theme, so the theme itself has to come from the same tokens.
        // A seeded ColorScheme here would give the window two palettes, which
        // is how the chrome ended up dark on a light build.
        final accentKey = c.settings.themeColorKey;

        final home = widget.homeOverride ??
            (c.loading
                ? _desktopFrame(
                    c,
                    const Scaffold(
                      body: Center(child: CircularProgressIndicator()),
                    ),
                  )
                : !c.settings.onboardingDone
                    ? _desktopFrame(
                        c,
                        OnboardingScreen(
                          initialSettings: c.settings,
                          onCompleted: c.updateSettings,
                        ),
                      )
                    : MiniModeHost(
                        controller: c,
                        fullShell: MainShell(controller: c),
                      ));

        final app = KeyedSubtree(
          key: _appSubtreeKey,
          child: MaterialApp(
            navigatorKey: c.navigatorKey,
            scaffoldMessengerKey: c.messengerKey,
            debugShowCheckedModeBanner: false,
            builder: (context, child) {
              final theme = Theme.of(context);
              final isWide = MediaQuery.sizeOf(context).width >= 600;
              return Theme(
                data: theme.copyWith(
                  snackBarTheme: isWide
                      ? theme.snackBarTheme.copyWith(
                          width: 420,
                          insetPadding: const EdgeInsets.only(bottom: 20),
                        )
                      : theme.snackBarTheme.copyWith(
                          insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        ),
                ),
                child: ClerkSessionBridge(
                  onUserIdChanged: c.handleClerkUserChanged,
                  child: child ?? const SizedBox.shrink(),
                ),
              );
            },
            title: 'ساعتي',
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            themeMode: c.settings.darkMode ? ThemeMode.dark : ThemeMode.light,
            theme: buildDesktopTheme(
              brightness: Brightness.light,
              accent: SaatyAccents.resolve(accentKey, Brightness.light),
            ),
            darkTheme: buildDesktopTheme(
              brightness: Brightness.dark,
              accent: SaatyAccents.resolve(accentKey, Brightness.dark),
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

  /// Wraps pre-shell desktop screens (loading and onboarding) in Saaty's
  /// custom [DesktopTitleBar] so Windows users can still drag, minimise,
  /// maximise, and close the window when the native frame is hidden.
  Widget _desktopFrame(AppController c, Widget child) {
    if (!c.capabilities.isDesktop) return child;
    return Builder(
      builder: (ctx) {
        final brightness = Theme.of(ctx).brightness;
        final accent = SaatyAccents.resolve(
          c.settings.themeColorKey,
          brightness,
        );
        final palette = SaatyPalette.of(brightness).withAccent(accent);
        final metrics = SaatyMetrics.forWidth(MediaQuery.sizeOf(ctx).width);
        return SaatyPaletteScope(
          palette: palette,
          metrics: metrics,
          child: Scaffold(
            backgroundColor: palette.canvas,
            body: Column(
              children: [
                DesktopTitleBar(
                  title: 'ساعتي',
                  showWindowControls: true,
                  onMinimize: () => c.dependencies.window.minimize(),
                  onMaximizeToggle: () =>
                      c.dependencies.window.toggleMaximize(),
                  onClose: () => unawaited(c.desktopShell.quit()),
                  onDragStart: () => c.dependencies.window.startDragging(),
                ),
                Expanded(child: child),
              ],
            ),
          ),
        );
      },
    );
  }
}
