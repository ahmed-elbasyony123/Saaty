import 'dart:async';

import '../../platform/desktop/desktop_shell_policy.dart';
import '../../platform/desktop/desktop_window_service.dart';
import '../../platform/platform.dart';
import '../../services/app_log.dart';

/// Owns the desktop window and tray lifecycle: what the tray rows do, what the
/// close button does, and what happens on the way out.
///
/// The app's own actions arrive as callbacks, so this holds no UI and no
/// controller of its own.
class DesktopShellController {
  DesktopShellController({
    required this.dependencies,
    required this.onOpenCheckin,
    required this.onTogglePomodoro,
    required this.onToggleMiniMode,
    required this.onLockNow,
    required this.onQuit,
    required this.isLockEnabled,
    required this.isTimerRunning,
    required this.readTaskText,
    required this.readRemainingSeconds,
    required this.saveCloseToTrayChoice,
    this.isCountdownEnabled,
    this.isInMiniMode,
    this.beforeQuit,
  });

  final AppDependencies dependencies;
  final void Function() onOpenCheckin;
  final void Function() onTogglePomodoro;
  final void Function() onToggleMiniMode;
  final void Function() onLockNow;
  final void Function() onQuit;
  final bool Function() isLockEnabled;
  final bool Function() isTimerRunning;
  final String? Function() readTaskText;
  final int Function() readRemainingSeconds;

  /// Persists "do not show the close-to-tray notice again".
  final Future<void> Function() saveCloseToTrayChoice;

  /// Whether the tray tooltip carries the countdown (#32). Absent means yes.
  final bool Function()? isCountdownEnabled;

  /// Whether the window is currently in Mini Mode. Absent means false.
  final bool Function()? isInMiniMode;

  /// Runs once on the way out, before the process ends: a chance to leave the
  /// shared session in an honest state rather than a row nobody owns.
  final Future<void> Function()? beforeQuit;

  Timer? _tooltipTicker;
  bool _closeToTray = true;
  bool _noticeShown = false;
  bool _initialized = false;
  void Function()? _showCloseNotice;

  bool get closeToTray => _closeToTray;

  /// Called once when the window first hides to the tray, so the user is not
  /// left wondering where the app went.
  void onShowCloseNotice(void Function() handler) => _showCloseNotice = handler;

  void setCloseToTray(bool enabled) {
    _closeToTray = enabled;
  }

  Future<void> initialize({DesktopLaunchArgs launch = const DesktopLaunchArgs()}) async {
    if (_initialized) return;
    _initialized = true;
    try {
      await dependencies.window.initialize();
      dependencies.window.onCloseRequested(() {
        unawaited(handleCloseRequest());
      });
      await dependencies.tray.initialize(
        onOpenApp: _openApp,
        onTogglePomodoro: onTogglePomodoro,
        onQuickCheckin: onOpenCheckin,
        onToggleMiniMode: onToggleMiniMode,
        onLockNow: onLockNow,
        onQuit: quit,
      );
      await refreshTray();
      _startTooltipTicker();
    } catch (e, st) {
      logError('desktopShellInitialize', e, st);
    }
  }

  /// Keeps the tooltip's countdown honest while a timer runs.
  ///
  /// This reads the timer; it does not drive it. The session clock lives in
  /// the timer session controller (#71), and a loop that only reads cannot fight it
  /// for the clock.
  void _startTooltipTicker() {
    _tooltipTicker?.cancel();
    _tooltipTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!isTimerRunning()) return;
      unawaited(_refreshTooltip());
    });
  }

  Future<void> _refreshTooltip() async {
    try {
      await dependencies.tray.updateTooltip(
        DesktopShellPolicy.trayTooltip(
          timerRunning: isTimerRunning(),
          remainingSeconds: readRemainingSeconds(),
          taskText: readTaskText(),
          countdownEnabled: isCountdownEnabled?.call() ?? true,
        ),
      );
    } catch (e, st) {
      logError('desktopShellTooltip', e, st);
    }
  }

  /// Stops the tooltip loop and clears native listeners. Safe to call more than once.
  void dispose() {
    _tooltipTicker?.cancel();
    _tooltipTicker = null;
    final window = dependencies.window;
    if (window is DesktopWindowService) {
      window.clearListeners();
    }
  }

  /// Keeps the tray in step with the timer and the lock state.
  Future<void> refreshTray() async {
    try {
      await dependencies.tray.updateState(
        timerRunning: isTimerRunning(),
        lockEnabled: isLockEnabled(),
        inMiniMode: isInMiniMode?.call() ?? false,
      );
      await _refreshTooltip();
    } catch (e, st) {
      logError('desktopShellRefreshTray', e, st);
    }
  }

  /// Brings the window back from the tray.
  ///
  /// The runner already restores and focuses the native window when a second
  /// launch is forwarded, but the Dart side still believes the window is
  /// hidden, so showing it through the window service is what keeps the two in
  /// step (flagged when #26 landed).
  Future<void> _openApp() async {
    await dependencies.window.show();
    await dependencies.window.focus();
  }

  /// Hides the window in the tray. Mini Mode's close button uses this: closing
  /// a pinned mini window should leave the session running, not end it.
  Future<void> hideToTray() async {
    await dependencies.window.hide();
  }

  /// What the close button does. Returns true when the window was hidden, so
  /// the caller can skip the default quit path.
  Future<bool> handleCloseRequest() async {
    final action = DesktopShellPolicy.closeAction(closeToTrayEnabled: _closeToTray);
    if (action == DesktopCloseAction.quit) {
      await quit();
      return false;
    }
    await dependencies.window.hide();
    if (DesktopShellPolicy.shouldShowCloseToTrayNotice(
      closeToTrayEnabled: _closeToTray,
      noticeAlreadyShown: _noticeShown,
    )) {
      _noticeShown = true;
      await saveCloseToTrayChoice();
      _showCloseNotice?.call();
    }
    return true;
  }

  /// Leaves cleanly: remember where the window was, then hand control back to
  /// the caller's quit path.
  Future<void> quit() async {
    try {
      await beforeQuit?.call();
    } catch (e, st) {
      logError('desktopShellBeforeQuit', e, st);
    }
    try {
      final window = dependencies.window;
      if (window is DesktopWindowService && !dependencies.miniMode.isMiniMode) {
        await window.persistBounds();
      }
      await dependencies.tray.dispose();
    } catch (e, st) {
      logError('desktopShellQuit', e, st);
    }
    onQuit();
  }
}
