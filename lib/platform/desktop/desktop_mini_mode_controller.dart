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
      await _applySurface(areas);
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

  Future<void> _applySurface(List<DisplayWorkArea> areas) async {
    final size = MiniModePolicy.sizeFor(_style, _surface);
    final bounds = MiniModePolicy.place(
      anchor: _fullBounds,
      workAreas: areas,
      size: size,
    );
    await window.restoreBounds(bounds);
  }

  void _notify() => _onStateChanged?.call();
}
