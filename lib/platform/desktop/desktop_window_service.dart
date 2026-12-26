import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import '../../services/app_log.dart';
import '../desktop_shell.dart';
import 'desktop_shell_policy.dart';
import 'window_bounds_store.dart';

/// The window-manager calls the service needs, behind a seam so the rules can
/// be tested without a real window.
abstract class WindowDriver {
  Future<void> ensureInitialized();
  Future<void> setMinimumSize(Size size);
  Future<Rect?> currentBounds();
  Future<List<DisplayWorkArea>> workAreas();
  Future<void> setBounds(Rect bounds);
  Future<void> show();
  Future<void> hide();
  Future<void> focus();
  Future<void> minimize();
  Future<void> toggleMaximize();
  Future<void> setFullScreen(bool fullScreen) async {}
  Future<void> close();
  Future<bool> isVisible();
  Future<bool> isMaximized();
  Future<void> setAlwaysOnTop(bool alwaysOnTop);

  /// Keeps the window from closing itself, so the shell can decide what the
  /// close button does.
  Future<void> setPreventClose(bool preventClose);

  /// Runs when the user asks to close the window.
  void onCloseRequested(void Function() handler);

  /// Runs when the window gains or loses focus, including minimise and
  /// restore. Default no-op so a driver that does not report focus still
  /// satisfies the seam.
  void onFocusChanged(void Function(bool focused) handler) {}

  /// Removes listeners registered with [onCloseRequested] / [onFocusChanged].
  void clearListeners() {}

  /// Hides the OS frame so the app draws its own title bar. Platforms without
  /// a frame keep the default body.
  Future<void> useCustomTitleBar() async {}

  /// Begins an OS window drag from a point the app chose.
  Future<void> startDragging() async {}
}

/// [WindowDriver] backed by `window_manager` and `screen_retriever`.
class WindowManagerDriver implements WindowDriver {
  final List<WindowListener> _listeners = [];

  @override
  Future<void> ensureInitialized() => windowManager.ensureInitialized();

  @override
  Future<void> setMinimumSize(Size size) => windowManager.setMinimumSize(size);

  @override
  Future<void> useCustomTitleBar() => windowManager.setTitleBarStyle(
    TitleBarStyle.hidden,
    windowButtonVisibility: false,
  );

  @override
  Future<void> startDragging() => windowManager.startDragging();

  @override
  Future<Rect?> currentBounds() async {
    final bounds = await windowManager.getBounds();
    return bounds;
  }

  @override
  Future<List<DisplayWorkArea>> workAreas() async {
    final displays = await screenRetriever.getAllDisplays();
    return [
      for (final display in displays)
        DisplayWorkArea(
          x: display.visiblePosition?.dx ?? 0,
          y: display.visiblePosition?.dy ?? 0,
          width: display.visibleSize?.width ?? display.size.width,
          height: display.visibleSize?.height ?? display.size.height,
        ),
    ];
  }

  @override
  Future<void> setBounds(Rect bounds) => windowManager.setBounds(bounds);

  @override
  Future<void> show() => windowManager.show();

  @override
  Future<void> setFullScreen(bool fullScreen) =>
      windowManager.setFullScreen(fullScreen);

  @override
  Future<void> hide() => windowManager.hide();

  @override
  Future<void> focus() => windowManager.focus();

  @override
  Future<void> minimize() => windowManager.minimize();

  @override
  Future<void> toggleMaximize() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  @override
  Future<void> close() => windowManager.close();

  @override
  Future<bool> isVisible() => windowManager.isVisible();

  @override
  Future<bool> isMaximized() => windowManager.isMaximized();

  @override
  Future<void> setAlwaysOnTop(bool alwaysOnTop) =>
      windowManager.setAlwaysOnTop(alwaysOnTop);

  @override
  Future<void> setPreventClose(bool preventClose) =>
      windowManager.setPreventClose(preventClose);

  @override
  void onCloseRequested(void Function() handler) {
    final listener = _CloseListener(handler);
    _listeners.add(listener);
    windowManager.addListener(listener);
  }

  @override
  void onFocusChanged(void Function(bool focused) handler) {
    final listener = _FocusListener(handler);
    _listeners.add(listener);
    windowManager.addListener(listener);
  }

  @override
  void clearListeners() {
    for (final listener in _listeners) {
      windowManager.removeListener(listener);
    }
    _listeners.clear();
  }
}

/// Reports focus loss and minimise as "not focused", and the way back as
/// "focused". Desktop only: this is evidence about attention, not absence
/// (#92), and it feeds `unfocused_sec` rather than `away_sec`.
class _FocusListener with WindowListener {
  _FocusListener(this.handler);
  final void Function(bool focused) handler;

  @override
  void onWindowFocus() => handler(true);

  @override
  void onWindowRestore() => handler(true);

  @override
  void onWindowBlur() => handler(false);

  @override
  void onWindowMinimize() => handler(false);
}

class _CloseListener with WindowListener {
  _CloseListener(this.handler);
  final void Function() handler;

  @override
  void onWindowClose() => handler();
}

/// The desktop window, with the geometry rules from [DesktopShellPolicy].
class DesktopWindowService implements WindowService {
  DesktopWindowService({
    WindowDriver? driver,
    WindowBoundsStore? store,
    bool startHidden = false,
    bool? isSupported,
  }) : _driver = driver ?? WindowManagerDriver(),
       _store = store ?? const SharedPreferencesWindowBoundsStore(),
       _startHidden = startHidden,
       _isSupported = isSupported;

  final WindowDriver _driver;
  final WindowBoundsStore _store;
  final bool _startHidden;

  /// Tests drive the rules on a host that is not Windows by forcing this on.
  final bool? _isSupported;

  bool _initialized = false;

  /// Forwards the window's focus changes to [handler]. Desktop only.
  void onFocusChanged(void Function(bool focused) handler) {
    if (!isSupported) return;
    try {
      _driver.onFocusChanged(handler);
    } catch (e, st) {
      logError('windowFocusListener', e, st);
    }
  }

  /// Removes registered native window listeners. Safe to call more than once.
  void clearListeners() {
    if (!isSupported) return;
    try {
      _driver.clearListeners();
    } catch (e, st) {
      logError('windowClearListeners', e, st);
    }
  }

  @override
  Future<void> setFullScreen(bool fullScreen) async {
    if (!isSupported) return;
    try {
      await _driver.setFullScreen(fullScreen);
    } catch (e, st) {
      logError('windowSetFullScreen', e, st);
    }
  }

  /// The tray and the window are Windows-only for now (#29); other desktops
  /// keep the no-op behaviour until their own ticket.
  @override
  bool get isSupported => _isSupported ?? Platform.isWindows;

  /// Puts the window in the middle of the primary display (#32).
  ///
  /// It runs the same policy that decides where a saved window opens, so
  /// "reset the position" and "first launch" cannot disagree.
  Future<void> recenter() async {
    if (!isSupported) return;
    final bounds = DesktopShellPolicy.resolve(
      saved: null,
      workAreas: await _driver.workAreas(),
    );
    await _driver.setBounds(
      Rect.fromLTWH(bounds.x, bounds.y, bounds.width, bounds.height),
    );
  }

  @override
  Future<void> initialize() async {
    if (!isSupported || _initialized) return;
    try {
      await _driver.ensureInitialized();
      // The app draws its own 38 px title bar, so the OS frame goes away
      // before the window is ever shown.
      await _driver.useCustomTitleBar();
      // The shell decides what closing means, so the window must not close
      // itself on the way out.
      await _driver.setPreventClose(true);
      await _driver.setMinimumSize(
        const Size(DesktopShellPolicy.minWidth, DesktopShellPolicy.minHeight),
      );
      final resolved = DesktopShellPolicy.resolve(
        saved: await _store.load(),
        workAreas: await _driver.workAreas(),
      );
      await _driver.setBounds(
        Rect.fromLTWH(resolved.x, resolved.y, resolved.width, resolved.height),
      );
      _initialized = true;
      if (_startHidden) {
        await _driver.hide();
      } else {
        await _driver.show();
        await _driver.focus();
      }
    } catch (e, st) {
      logError('windowInitialize', e, st);
    }
  }

  @override
  Future<void> show() => _guard(_driver.show);

  @override
  Future<void> hide() => _guard(_driver.hide);

  @override
  Future<void> focus() => _guard(_driver.focus);

  @override
  Future<void> minimize() => _guard(_driver.minimize);

  @override
  Future<void> toggleMaximize() => _guard(_driver.toggleMaximize);

  @override
  Future<void> startDragging() => _guard(_driver.startDragging);

  @override
  Future<void> close() async {
    // Closing is a window operation, not a process one: the process stays alive
    // in the tray, which is the whole point of close-to-tray.
    await _guard(_driver.hide);
  }

  @override
  Future<void> setAlwaysOnTop(bool alwaysOnTop) =>
      _guard(() => _driver.setAlwaysOnTop(alwaysOnTop));

  @override
  Future<void> setSize({required double width, required double height}) async {
    if (!isSupported) return;
    try {
      final current = await _driver.currentBounds();
      final area = await _driver.workAreas();
      final resolved = DesktopShellPolicy.resolve(
        saved: WindowBounds(
          x: current?.left ?? 0,
          y: current?.top ?? 0,
          width: width,
          height: height,
        ),
        workAreas: area,
      );
      await _driver.setBounds(
        Rect.fromLTWH(resolved.x, resolved.y, resolved.width, resolved.height),
      );
    } catch (e, st) {
      logError('windowSetSize', e, st);
    }
  }

  @override
  Future<void> setMinimumSize({
    required double width,
    required double height,
  }) async {
    if (!isSupported) return;
    try {
      await _driver.setMinimumSize(Size(width, height));
    } catch (e, st) {
      logError('windowSetMinimumSize', e, st);
    }
  }

  @override
  Future<List<DisplayWorkArea>> workAreas() async {
    if (!isSupported) return const [];
    try {
      return await _driver.workAreas();
    } catch (e, st) {
      logError('windowWorkAreas', e, st);
      return const [];
    }
  }

  @override
  Future<bool> isVisible() async {
    if (!isSupported) return false;
    try {
      return await _driver.isVisible();
    } catch (e, st) {
      logError('windowIsVisible', e, st);
      return false;
    }
  }

  @override
  Future<bool> isMaximized() async {
    if (!isSupported) return false;
    try {
      return await _driver.isMaximized();
    } catch (e, st) {
      logError('windowIsMaximized', e, st);
      return false;
    }
  }

  @override
  Future<WindowBounds?> getBounds() async {
    if (!isSupported) return null;
    try {
      final rect = await _driver.currentBounds();
      if (rect == null) return null;
      return WindowBounds(
        x: rect.left,
        y: rect.top,
        width: rect.width,
        height: rect.height,
      );
    } catch (e, st) {
      logError('windowGetBounds', e, st);
      return null;
    }
  }

  @override
  void onCloseRequested(void Function() handler) {
    if (!isSupported) return;
    try {
      _driver.onCloseRequested(handler);
    } catch (e, st) {
      logError('windowOnClose', e, st);
    }
  }

  @override
  Future<void> restoreBounds(WindowBounds bounds) async {
    if (!isSupported) return;
    try {
      await _driver.setBounds(
        Rect.fromLTWH(bounds.x, bounds.y, bounds.width, bounds.height),
      );
    } catch (e, st) {
      logError('windowRestoreBounds', e, st);
    }
  }

  /// Saves the geometry the user left the window at, so the next launch opens
  /// where they expect.
  Future<void> persistBounds() async {
    final bounds = await getBounds();
    if (bounds == null) return;
    await _store.save(bounds);
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (!isSupported) return;
    try {
      await action();
    } catch (e, st) {
      logError('windowAction', e, st);
    }
  }
}
