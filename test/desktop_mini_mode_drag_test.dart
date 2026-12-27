import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/desktop/desktop_mini_mode_controller.dart';
import 'package:saaty_journal/platform/desktop_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Moving the mini window (#164).
///
/// The mini window is frameless and the full shell behind it is inert, so
/// without an explicit drag it cannot be moved at all. The controller owns the
/// two halves: starting the OS drag, and clamping plus remembering the result.
class _FakeWindow implements WindowService {
  WindowBounds? bounds =
      const WindowBounds(x: 100, y: 80, width: 320, height: 228);
  List<DisplayWorkArea> areas = const [
    DisplayWorkArea(x: 0, y: 0, width: 1920, height: 1080),
  ];
  int dragStarts = 0;
  final List<WindowBounds> restored = [];

  @override
  bool get isSupported => true;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> show() async {}
  @override
  Future<void> hide() async {}
  @override
  Future<void> focus() async {}
  @override
  Future<void> minimize() async {}
  @override
  Future<void> toggleMaximize() async {}
  @override
  Future<void> setFullScreen(bool fullScreen) async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> setAlwaysOnTop(bool value) async {}
  @override
  Future<void> setSize({required double width, required double height}) async {}
  @override
  Future<void> setMinimumSize({
    required double width,
    required double height,
  }) async {}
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
  Future<void> startDragging() async => dragStarts++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeWindow window;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    window = _FakeWindow();
  });

  DesktopMiniModeController build() =>
      DesktopMiniModeController(window: window, isSupported: true);

  test('the mini surface starts an OS drag', () async {
    final controller = build();
    await controller.enterMiniMode();

    await controller.beginDrag();

    expect(window.dragStarts, 1);
  });

  test('a drag outside the display is clamped back on release', () async {
    final controller = build();
    await controller.enterMiniMode();

    // Dragged past the right and bottom edges.
    window.bounds = const WindowBounds(x: 5000, y: 5000, width: 320, height: 228);
    await controller.endDrag();

    final clamped = window.restored.last;
    expect(clamped.x, 1920 - 320);
    expect(clamped.y, 1080 - 228);
  });

  test('where the window was left is remembered and reused', () async {
    final controller = build();
    await controller.enterMiniMode();

    window.bounds = const WindowBounds(x: 640, y: 360, width: 320, height: 228);
    await controller.endDrag();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(DesktopMiniModeController.miniBoundsPrefsKey),
        '640,360');

    // A new session in Mini Mode opens where the last one was left.
    final second = DesktopMiniModeController(window: window, isSupported: true);
    await second.exitMiniMode();
    await second.enterMiniMode();

    expect(window.bounds?.x, 640);
    expect(window.bounds?.y, 360);
  });

  test('a surface change keeps the window where the user put it', () async {
    final controller = build();
    await controller.enterMiniMode();

    window.bounds = const WindowBounds(x: 640, y: 360, width: 320, height: 228);
    await controller.setSurface(MiniModeSurface.checkin);

    expect(window.bounds?.x, 640, reason: 'not dragged back to the corner');
    expect(window.bounds?.y, 360);
  });

  test('a drag outside Mini Mode is ignored', () async {
    final controller = build();

    await controller.beginDrag();
    await controller.endDrag();

    expect(window.dragStarts, 0);
    expect(window.restored, isEmpty);
  });
}
