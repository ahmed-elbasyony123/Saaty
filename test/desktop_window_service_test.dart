import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/desktop/desktop_shell_policy.dart';
import 'package:saaty_journal/platform/desktop_shell.dart';
import 'package:saaty_journal/platform/desktop/desktop_window_service.dart';
import 'package:saaty_journal/platform/desktop/window_bounds_store.dart';

class _FakeDriver implements WindowDriver {
  _FakeDriver({
    this.bounds = const Rect.fromLTWH(0, 0, 800, 600),
  });

  Rect bounds;
  List<DisplayWorkArea> areas = const [
    DisplayWorkArea(x: 0, y: 0, width: 1920, height: 1080),
  ];
  void Function(bool focused)? focusHandler;

  @override
  void onFocusChanged(void Function(bool focused) handler) {
    focusHandler = handler;
  }

  bool initialized = false;
  Size? minimumSize;
  int showCalls = 0;
  int hideCalls = 0;
  int focusCalls = 0;
  int closeCalls = 0;
  bool alwaysOnTop = false;

  bool customTitleBar = false;
  int dragCalls = 0;

  @override
  Future<void> ensureInitialized() async => initialized = true;

  @override
  Future<void> useCustomTitleBar() async => customTitleBar = true;

  @override
  Future<void> startDragging() async => dragCalls++;

  @override
  Future<void> setFullScreen(bool fullScreen) async {}

  @override
  Future<void> setMinimumSize(Size size) async => minimumSize = size;

  @override
  Future<Rect?> currentBounds() async => bounds;

  @override
  Future<List<DisplayWorkArea>> workAreas() async => areas;

  @override
  Future<void> setBounds(Rect next) async => bounds = next;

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
  Future<void> close() async => closeCalls++;

  @override
  Future<bool> isVisible() async => true;

  @override
  Future<bool> isMaximized() async => false;

  @override
  Future<void> setAlwaysOnTop(bool value) async => alwaysOnTop = value;

  @override
  void clearListeners() {}

  bool preventClose = false;
  void Function()? closeRequested;

  @override
  Future<void> setPreventClose(bool value) async => preventClose = value;

  @override
  void onCloseRequested(void Function() handler) => closeRequested = handler;
}

void main() {
  test('a first launch opens centered at the default size', () async {
    final driver = _FakeDriver();
    final store = InMemoryWindowBoundsStore();
    final service =
        DesktopWindowService(driver: driver, store: store, isSupported: true);

    await service.initialize();

    expect(driver.initialized, isTrue);
    expect(driver.minimumSize, const Size(860, 620));
    expect(driver.bounds.width, DesktopShellPolicy.defaultWidth);
    expect(driver.bounds.left, (1920 - DesktopShellPolicy.defaultWidth) / 2);
    expect(driver.showCalls, 1);
    expect(driver.focusCalls, 1);
  });

  test('the OS frame is hidden before the window is ever shown', () async {
    final driver = _FakeDriver();
    final service = DesktopWindowService(
        driver: driver,
        store: InMemoryWindowBoundsStore(),
        isSupported: true,
      );

    await service.initialize();

    expect(driver.customTitleBar, isTrue,
        reason: 'the app draws its own 38 px title bar');
    expect(driver.showCalls, 1);
  });

  test('dragging the app title bar moves the window', () async {
    final driver = _FakeDriver();
    final service = DesktopWindowService(
        driver: driver,
        store: InMemoryWindowBoundsStore(),
        isSupported: true,
      );
    await service.initialize();

    await service.startDragging();

    expect(driver.dragCalls, 1);
  });

  test('a saved position is restored on the next launch', () async {
    final driver = _FakeDriver();
    final store = InMemoryWindowBoundsStore(
      const WindowBounds(x: 200, y: 120, width: 1200, height: 800),
    );
    final service =
        DesktopWindowService(driver: driver, store: store, isSupported: true);

    await service.initialize();

    expect(driver.bounds.left, 200);
    expect(driver.bounds.top, 120);
    expect(driver.bounds.width, 1200);
  });

  test('a saved position on a disconnected monitor falls back to centered',
      () async {
    final driver = _FakeDriver();
    final store = InMemoryWindowBoundsStore(
      const WindowBounds(x: 3000, y: 100, width: 1200, height: 800),
    );
    final service =
        DesktopWindowService(driver: driver, store: store, isSupported: true);

    await service.initialize();

    expect(driver.bounds.width, DesktopShellPolicy.defaultWidth);
    expect(driver.bounds.left, (1920 - DesktopShellPolicy.defaultWidth) / 2);
  });

  test('a silent launch starts hidden instead of showing the window', () async {
    final driver = _FakeDriver();
    final service = DesktopWindowService(
      driver: driver,
      store: InMemoryWindowBoundsStore(),
      startHidden: true,
      isSupported: true,
    );

    await service.initialize();

    expect(driver.hideCalls, 1);
    expect(driver.showCalls, 0);
  });

  test('closing hides the window and leaves the process running', () async {
    final driver = _FakeDriver();
    final service = DesktopWindowService(
      driver: driver,
      store: InMemoryWindowBoundsStore(),
      isSupported: true,
    );

    await service.close();

    expect(driver.hideCalls, 1);
    expect(driver.closeCalls, 0);
  });

  test('the window does not close itself: the shell decides', () async {
    final driver = _FakeDriver();
    final service = DesktopWindowService(
      driver: driver,
      store: InMemoryWindowBoundsStore(),
      isSupported: true,
    );

    await service.initialize();
    var requested = 0;
    service.onCloseRequested(() => requested++);
    driver.closeRequested!();

    expect(driver.preventClose, isTrue);
    expect(requested, 1);
  });

  test('persistBounds remembers where the user left the window', () async {
    final driver = _FakeDriver(bounds: const Rect.fromLTWH(40, 50, 1000, 700));
    final store = InMemoryWindowBoundsStore();
    final service =
        DesktopWindowService(driver: driver, store: store, isSupported: true);

    await service.persistBounds();

    expect(store.saved!.x, 40);
    expect(store.saved!.y, 50);
    expect(store.saved!.width, 1000);
  });

  test('setSize still respects the minimum and the display', () async {
    final driver = _FakeDriver();
    final service = DesktopWindowService(
      driver: driver,
      store: InMemoryWindowBoundsStore(),
      isSupported: true,
    );

    await service.setSize(width: 400, height: 300);

    expect(driver.bounds.width, DesktopShellPolicy.minWidth);
    expect(driver.bounds.height, DesktopShellPolicy.minHeight);
  });
}
