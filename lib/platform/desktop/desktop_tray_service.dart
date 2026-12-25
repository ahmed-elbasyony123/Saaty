import 'dart:io';

import 'package:tray_manager/tray_manager.dart' as tray;

import '../../services/app_log.dart';
import '../desktop_shell.dart';
import 'desktop_shell_policy.dart';

/// One row in the tray menu.
class TrayMenuEntry {
  const TrayMenuEntry({required this.id, required this.label});

  final String id;
  final String label;

  @override
  bool operator ==(Object other) =>
      other is TrayMenuEntry && other.id == id && other.label == label;

  @override
  int get hashCode => Object.hash(id, label);
}

/// The tray's plugin calls, behind a seam so the menu can be tested without a
/// system tray.
abstract class TrayDriver {
  Future<void> setIcon(String assetPath);
  Future<void> setTooltip(String tooltip);
  Future<void> setMenu(List<TrayMenuEntry> entries);
  Future<void> popUpMenu() async {}
  void onLeftClick(void Function() handler);
  void onRightClick(void Function() handler);
  void onMenuClick(void Function(String id) handler);
  Future<void> dispose();
}

/// [TrayDriver] backed by `tray_manager`.
class TrayManagerDriver implements TrayDriver {
  final List<tray.TrayListener> _listeners = [];

  @override
  Future<void> setIcon(String assetPath) => tray.trayManager.setIcon(assetPath);

  @override
  Future<void> setTooltip(String tooltip) =>
      tray.trayManager.setToolTip(tooltip);

  @override
  Future<void> setMenu(List<TrayMenuEntry> entries) => tray.trayManager
      .setContextMenu(tray.Menu(items: _items(entries)));

  @override
  Future<void> popUpMenu() => tray.trayManager.popUpContextMenu();

  List<tray.MenuItem> _items(List<TrayMenuEntry> entries) {
    final items = <tray.MenuItem>[];
    for (final entry in entries) {
      if (entry.id == '-') {
        items.add(tray.MenuItem.separator());
      } else {
        items.add(
          tray.MenuItem(key: entry.id, label: entry.label),
        );
      }
    }
    return items;
  }

  @override
  void onLeftClick(void Function() handler) {
    final listener = _LeftClickListener(handler);
    _listeners.add(listener);
    tray.trayManager.addListener(listener);
  }

  @override
  void onRightClick(void Function() handler) {
    final listener = _RightClickListener(handler);
    _listeners.add(listener);
    tray.trayManager.addListener(listener);
  }

  @override
  void onMenuClick(void Function(String id) handler) {
    final listener = _MenuClickListener(handler);
    _listeners.add(listener);
    tray.trayManager.addListener(listener);
  }

  @override
  Future<void> dispose() async {
    for (final listener in _listeners) {
      tray.trayManager.removeListener(listener);
    }
    _listeners.clear();
    await tray.trayManager.destroy();
  }
}

class _LeftClickListener with tray.TrayListener {
  _LeftClickListener(this.handler);
  final void Function() handler;

  @override
  void onTrayIconMouseDown() => handler();
}

class _RightClickListener with tray.TrayListener {
  _RightClickListener(this.handler);
  final void Function() handler;

  @override
  void onTrayIconRightMouseDown() => handler();
}

class _MenuClickListener with tray.TrayListener {
  _MenuClickListener(this.handler);
  final void Function(String id) handler;

  @override
  void onTrayMenuItemClick(tray.MenuItem menuItem) {
    final key = menuItem.key;
    if (key != null) handler(key);
  }
}

/// The Windows system tray icon and menu.
class DesktopTrayService implements TrayService {
  DesktopTrayService({
    TrayDriver? driver,
    bool? isSupported,
    String iconAsset = 'assets/icon/tray_icon.ico',
  })  : _driver = driver ?? TrayManagerDriver(),
        _isSupported = isSupported,
        _iconAsset = iconAsset;

  final TrayDriver _driver;
  final bool? _isSupported;
  final String _iconAsset;

  bool _initialized = false;
  bool _timerRunning = false;
  bool _lockEnabled = false;
  bool _inMiniMode = false;
  String _tooltip = '';

  void Function()? _onOpenApp;
  void Function()? _onTogglePomodoro;
  void Function()? _onQuickCheckin;
  void Function()? _onToggleMiniMode;
  void Function()? _onLockNow;
  void Function()? _onQuit;

  /// The tray is Windows-only for now (#29).
  @override
  bool get isSupported => _isSupported ?? Platform.isWindows;

  @override
  Future<void> initialize({
    required void Function() onOpenApp,
    required void Function() onTogglePomodoro,
    required void Function() onQuickCheckin,
    required void Function() onToggleMiniMode,
    required void Function() onLockNow,
    required void Function() onQuit,
  }) async {
    _onOpenApp = onOpenApp;
    _onTogglePomodoro = onTogglePomodoro;
    _onQuickCheckin = onQuickCheckin;
    _onToggleMiniMode = onToggleMiniMode;
    _onLockNow = onLockNow;
    _onQuit = onQuit;
    if (!isSupported || _initialized) return;
    try {
      await _driver.setIcon(_iconAsset);
      _driver.onLeftClick(() => _onOpenApp?.call());
      _driver.onRightClick(() async {
        await _pushMenu();
        await _driver.popUpMenu();
      });
      _driver.onMenuClick(_handleMenuClick);
      await _pushMenu();
      _initialized = true;
    } catch (e, st) {
      logError('trayInitialize', e, st);
    }
  }

  void _handleMenuClick(String id) {
    switch (id) {
      case DesktopTrayService.openApp:
        _onOpenApp?.call();
        break;
      case DesktopTrayService.togglePomodoro:
        _onTogglePomodoro?.call();
        break;
      case DesktopTrayService.quickCheckin:
        _onQuickCheckin?.call();
        break;
      case DesktopTrayService.toggleMiniMode:
        _onToggleMiniMode?.call();
        break;
      case DesktopTrayService.lockNow:
        _onLockNow?.call();
        break;
      case DesktopTrayService.quit:
        _onQuit?.call();
        break;
    }
  }

  static const String openApp = 'open_app';
  static const String togglePomodoro = 'toggle_pomodoro';
  static const String quickCheckin = 'quick_checkin';
  static const String toggleMiniMode = 'toggle_mini_mode';
  static const String lockNow = 'lock_now';
  static const String quit = 'quit';

  /// The menu, as data.
  ///
  /// Lock Now only exists while the app lock is on: an entry that does nothing
  /// when tapped is worse than no entry. Pomodoro control and Mini Mode are not
  /// here yet: both need the timer to be driven from one place, which is its own
  /// ticket, and a Start button that does not keep ticking would be worse than
  /// no button.
  static List<TrayMenuEntry> menuEntries({required bool lockEnabled}) => [
        const TrayMenuEntry(id: openApp, label: 'افتح ساعتي'),
        const TrayMenuEntry(id: quickCheckin, label: 'تسجيل سريع'),
        if (lockEnabled) const TrayMenuEntry(id: lockNow, label: 'اقفل الآن'),
        const TrayMenuEntry(id: '-', label: ''),
        const TrayMenuEntry(id: quit, label: 'خروج'),
      ];

  @override
  Future<void> updateTooltip(String tooltip) async {
    _tooltip = tooltip;
    if (!isSupported) return;
    try {
      await _driver.setTooltip(tooltip);
    } catch (e, st) {
      logError('trayTooltip', e, st);
    }
  }

  @override
  Future<void> updateState({
    required bool timerRunning,
    required bool lockEnabled,
    required bool inMiniMode,
  }) async {
    final menuChanged = timerRunning != _timerRunning ||
        lockEnabled != _lockEnabled ||
        inMiniMode != _inMiniMode;
    _timerRunning = timerRunning;
    _lockEnabled = lockEnabled;
    _inMiniMode = inMiniMode;
    if (!menuChanged || !isSupported) return;
    await _pushMenu();
  }

  Future<void> _pushMenu() async {
    if (!isSupported) return;
    try {
      await _driver.setMenu(menuEntries(lockEnabled: _lockEnabled));
      if (_tooltip.isNotEmpty) await _driver.setTooltip(_tooltip);
    } catch (e, st) {
      logError('trayMenu', e, st);
    }
  }

  /// A notification the tray cannot draw becomes a Windows toast instead of
  /// disappearing.
  @override
  Future<void> notifyFallback({
    required String title,
    required String body,
  }) async {
    if (!isSupported) return;
    await updateTooltip(
      DesktopShellPolicy.trayTooltip(
        timerRunning: _timerRunning,
        remainingSeconds: 0,
        taskText: title,
      ),
    );
  }

  @override
  Future<void> dispose() async {
    if (!isSupported) return;
    try {
      await _driver.dispose();
    } catch (e, st) {
      logError('trayDispose', e, st);
    }
  }
}
