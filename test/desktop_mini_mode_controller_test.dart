import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/desktop/desktop_mini_mode_controller.dart';
import 'package:saaty_journal/platform/desktop/desktop_shell_policy.dart';
import 'package:saaty_journal/platform/desktop_shell.dart';

class _FakeWindow implements WindowService {
  _FakeWindow();

  WindowBounds? bounds = const WindowBounds(x: 100, y: 80, width: 1120, height: 760);
  List<DisplayWorkArea> areas = const [
    DisplayWorkArea(x: 0, y: 0, width: 1920, height: 1080),
  ];
  bool alwaysOnTop = false;
  double minimumWidth = DesktopShellPolicy.minWidth;
  double minimumHeight = DesktopShellPolicy.minHeight;
  int showCalls = 0;
  int focusCalls = 0;
  int hideCalls = 0;
  final List<WindowBounds> restored = [];

  @override
  bool get isSupported => true;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> show() async => showCalls++;
  @override
  Future<void> hide() async => hideCalls++;
  @override
  Future<void> focus() async => focusCalls++;
  @override
  Future<void> minimize() async {}
  @override
  Future<void> toggleMaximize() async {}
  @override
  Future<void> setFullScreen(bool fullScreen) async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> setAlwaysOnTop(bool value) async => alwaysOnTop = value;
  @override
  Future<void> setSize({required double width, required double height}) async {}
  @override
  Future<void> setMinimumSize({
    required double width,
    required double height,
  }) async {
    minimumWidth = width;
    minimumHeight = height;
  }

  @override
  Future<List<DisplayWorkArea>> workAreas() async => areas;
  @override
  Future<bool> isVisible() async => true;
  @override
  Future<bool> isMaximized() async => false;
  @override
  Future<WindowBounds?> getBounds() async => bounds;
  @override
  Future<void> restoreBounds(WindowBounds value) async {
    restored.add(value);
    bounds = value;
  }

  @override
  void onCloseRequested(void Function() handler) {}

  @override
  Future<void> startDragging() async {}
}

void main() {
  late _FakeWindow window;
  late DesktopMiniModeController controller;
  late int changes;

  setUp(() {
    window = _FakeWindow();
    changes = 0;
    controller = DesktopMiniModeController(window: window, isSupported: true)
      ..onStateChanged(() => changes++);
  });

  test('entering saves the full bounds, pins and shrinks to the card', () async {
    await controller.enterMiniMode();

    expect(controller.isMiniMode, isTrue);
    expect(controller.alwaysOnTop, isTrue);
    expect(window.alwaysOnTop, isTrue);
    expect(window.minimumWidth, 320);
    expect(window.minimumHeight, 228);
    expect(window.restored.single.width, 320);
    expect(window.restored.single.height, 228);
    expect(window.showCalls, 1);
    expect(window.focusCalls, 1);
    expect(controller.fullBounds?.width, 1120);
    expect(changes, greaterThan(0));
  });

  test('entering twice does not overwrite the saved full bounds', () async {
    await controller.enterMiniMode();
    final first = controller.fullBounds;
    await controller.enterMiniMode();
    expect(controller.fullBounds, same(first));
  });

  test('the check-in surface grows the window and the timer shrinks it back',
      () async {
    await controller.enterMiniMode();
    await controller.setSurface(MiniModeSurface.checkin);
    expect(window.bounds!.height, 376);
    await controller.setSurface(MiniModeSurface.timer);
    expect(window.bounds!.height, 228);
  });

  test('the PIN gate gets a window at least 304x372', () async {
    await controller.enterMiniMode();
    await controller.setSurface(MiniModeSurface.locked);
    expect(window.bounds!.width, greaterThanOrEqualTo(304));
    expect(window.bounds!.height, greaterThanOrEqualTo(372));
  });

  test('changing style while mini resizes and lowers the minimum', () async {
    await controller.enterMiniMode();
    await controller.setStyle(MiniModeStyle.pill);
    expect(window.minimumHeight, 72);
    expect(window.bounds!.height, 72);
    expect(window.bounds!.width, 392);
  });

  test('a style chosen in Full Mode applies on the next entry', () async {
    await controller.setStyle(MiniModeStyle.dock);
    expect(window.restored, isEmpty);
    await controller.enterMiniMode();
    expect(window.bounds!.width, 264);
    expect(window.bounds!.height, 368);
  });

  test('exiting restores the full window, its minimum and drops the pin',
      () async {
    await controller.enterMiniMode();
    await controller.exitMiniMode();

    expect(controller.isMiniMode, isFalse);
    expect(controller.alwaysOnTop, isFalse);
    expect(window.alwaysOnTop, isFalse);
    expect(window.minimumWidth, DesktopShellPolicy.minWidth);
    expect(window.minimumHeight, DesktopShellPolicy.minHeight);
    expect(window.bounds!.width, 1120);
    expect(window.bounds!.height, 760);
    expect(controller.fullBounds, isNull);
  });

  test('exit clamps Full Mode onto a display that still exists', () async {
    await controller.enterMiniMode();
    window.areas = const [DisplayWorkArea(x: 0, y: 0, width: 1024, height: 768)];
    await controller.exitMiniMode();
    expect(window.bounds!.width, lessThanOrEqualTo(1024));
    expect(window.bounds!.height, lessThanOrEqualTo(768));
  });

  test('the pin toggle only reaches the window while mini', () async {
    await controller.setAlwaysOnTop(true);
    expect(window.alwaysOnTop, isFalse);
    await controller.enterMiniMode();
    await controller.setAlwaysOnTop(false);
    expect(window.alwaysOnTop, isFalse);
    expect(controller.alwaysOnTop, isFalse);
  });

  test('an unsupported host does nothing', () async {
    final off = DesktopMiniModeController(window: window, isSupported: false);
    await off.enterMiniMode();
    expect(off.isMiniMode, isFalse);
    expect(window.restored, isEmpty);
    expect(window.alwaysOnTop, isFalse);
  });
}
