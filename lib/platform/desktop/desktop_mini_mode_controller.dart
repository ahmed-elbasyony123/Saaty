import 'package:shared_preferences/shared_preferences.dart';

import '../desktop_shell.dart';
import '../../services/app_log.dart';
import 'desktop_shell_policy.dart';
import 'mini_mode_policy.dart';

/// The real Mini Mode: one window that shrinks, pins itself on top and swaps
/// between the three validated layouts (#33).
///
/// It owns no UI and no timer. It moves the window and remembers where the full
/// window was, so the Full Mode tree that stays mounted underneath is the only
/// thing drawing the session. The surface size it asks for comes from
/// [MiniModePolicy], so the layouts and the window cannot drift apart.
class DesktopMiniModeController implements MiniModeController {
  /// Where the user last left the mini window, so Mini Mode opens there
  /// instead of jumping back to the full window's corner (#164).
  static const String miniBoundsPrefsKey = 'saaty_mini_bounds_v1';

  DesktopMiniModeController({
    required this.window,
    MiniModeStyle style = MiniModeStyle.card,
    bool? isSupported,
  }) : _style = style,
       _isSupported = isSupported;

  final WindowService window;

  /// Tests drive the rules on a host that is not Windows by forcing this on.
  final bool? _isSupported;

  MiniModeStyle _style;
  MiniModeSurface _surface = MiniModeSurface.timer;
  bool _isMiniMode = false;
  bool _alwaysOnTop = false;
  WindowBounds? _fullBounds;
  void Function()? _onStateChanged;

  @override
  bool get isSupported => _isSupported ?? window.isSupported;

  @override
  bool get isMiniMode => _isMiniMode;

  @override
  MiniModeStyle get style => _style;

  @override
  MiniModeSurface get surface => _surface;

  @override
  bool get alwaysOnTop => _alwaysOnTop;

  /// Where Full Mode was, while Mini Mode is on. Null in Full Mode.
  WindowBounds? get fullBounds => _fullBounds;

  @override
  void onStateChanged(void Function() handler) => _onStateChanged = handler;

  @override
  void clearStateChanged() => _onStateChanged = null;

  @override
  Future<void> enterMiniMode() async {
    if (!isSupported || _isMiniMode) return;
    try {
      _fullBounds = await window.getBounds();
      final areas = await window.workAreas();
      final minimum = MiniModePolicy.minimumSizeFor(_style);
      await window.setMinimumSize(
        width: minimum.width,
        height: minimum.height,
      );
      await window.setAlwaysOnTop(true);
      _alwaysOnTop = true;
      _isMiniMode = true;
      _surface = MiniModeSurface.timer;
      await _applySurface(areas, anchor: await _savedBounds());
      await window.show();
      await window.focus();
    } catch (e, st) {
      _isMiniMode = false;
      _alwaysOnTop = false;
      _fullBounds = null;
      try {
        await window.setAlwaysOnTop(false);
        await window.setMinimumSize(
          width: DesktopShellPolicy.minWidth,
          height: DesktopShellPolicy.minHeight,
        );
      } catch (_) {}
      logError('miniModeEnter', e, st);
    }
    _notify();
  }

  @override
  Future<void> exitMiniMode() async {
    if (!isSupported || !_isMiniMode) return;
    _isMiniMode = false;
    _surface = MiniModeSurface.timer;
    try {
      await window.setAlwaysOnTop(false);
      _alwaysOnTop = false;
      await window.setMinimumSize(
        width: DesktopShellPolicy.minWidth,
        height: DesktopShellPolicy.minHeight,
      );
      final areas = await window.workAreas();
      final target = MiniModePolicy.restoreBounds(
        saved: _fullBounds,
        workAreas: areas,
      );
      await window.restoreBounds(target);
    } catch (e, st) {
      logError('miniModeExit', e, st);
    }
    _fullBounds = null;
    _notify();
  }

  @override
  Future<void> toggle() async {
    if (_isMiniMode) {
      await exitMiniMode();
    } else {
      await enterMiniMode();
    }
  }

  @override
  Future<void> setStyle(MiniModeStyle style) async {
    if (_style == style) return;
    _style = style;
    if (_isMiniMode) {
      try {
        final minimum = MiniModePolicy.minimumSizeFor(style);
        await window.setMinimumSize(
          width: minimum.width,
          height: minimum.height,
        );
        await _applySurface(await window.workAreas());
      } catch (e, st) {
        logError('miniModeStyle', e, st);
      }
    }
    _notify();
  }

  @override
  Future<void> setSurface(MiniModeSurface surface) async {
    if (_surface == surface) return;
    _surface = surface;
    if (_isMiniMode) {
      try {
        await _applySurface(await window.workAreas());
      } catch (e, st) {
        logError('miniModeSurface', e, st);
      }
    }
    _notify();
  }

  @override
  Future<void> setAlwaysOnTop(bool alwaysOnTop) async {
    if (_alwaysOnTop == alwaysOnTop) return;
    _alwaysOnTop = alwaysOnTop;
    if (!_isMiniMode) return;
    try {
      await window.setAlwaysOnTop(alwaysOnTop);
    } catch (e, st) {
      logError('miniModePin', e, st);
    }
    _notify();
  }

  Future<void> _applySurface(
    List<DisplayWorkArea> areas, {
    WindowBounds? anchor,
  }) async {
    final size = MiniModePolicy.sizeFor(_style, _surface);
    // Where the window is now is the anchor: a surface change must not drag a
    // mini window the user has moved back to the full window's corner (#164).
    final current = anchor ?? await window.getBounds() ?? _fullBounds;
    final bounds = MiniModePolicy.place(
      anchor: current,
      workAreas: areas,
      size: size,
    );
    await window.restoreBounds(bounds);
  }

  /// The remembered mini position, or null when none was saved.
  Future<WindowBounds?> _savedBounds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(miniBoundsPrefsKey);
      if (raw == null) return null;
      final parts = raw.split(',');
      if (parts.length != 2) return null;
      final x = double.tryParse(parts[0]);
      final y = double.tryParse(parts[1]);
      if (x == null || y == null) return null;
      return WindowBounds(x: x, y: y, width: 0, height: 0);
    } catch (_) {
      // No store on this host (a test binding, or a platform without
      // preferences): Mini Mode simply opens at its default place.
      return null;
    }
  }

  @override
  Future<void> beginDrag() async {
    if (!_isMiniMode) return;
    try {
      await window.startDragging();
    } catch (e, st) {
      logError('miniModeDrag', e, st);
    }
  }

  @override
  Future<void> endDrag() async {
    if (!_isMiniMode) return;
    try {
      final bounds = await window.getBounds();
      if (bounds == null) return;
      final areas = await window.workAreas();
      final clamped = MiniModePolicy.place(
        anchor: bounds,
        workAreas: areas,
        size: MiniModeSize(bounds.width, bounds.height),
      );
      if (clamped.x != bounds.x || clamped.y != bounds.y) {
        await window.restoreBounds(clamped);
      }
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          miniBoundsPrefsKey,
          '${clamped.x.toStringAsFixed(0)},${clamped.y.toStringAsFixed(0)}',
        );
      } catch (_) {
        // Remembering the position is a nicety; failing to store it must not
        // break the drag that just happened.
      }
    } catch (e, st) {
      logError('miniModeDragEnd', e, st);
    }
  }

  void _notify() => _onStateChanged?.call();
}
