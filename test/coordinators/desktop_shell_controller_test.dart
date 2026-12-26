import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/desktop/desktop_shell_policy.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/coordinators/desktop_shell_controller.dart';

class _RecordingWindow implements WindowService {
  final List<String> calls = [];

  @override
  bool get isSupported => true;
  @override
  Future<void> initialize() async => calls.add('initialize');
  @override
  Future<void> show() async => calls.add('show');
  @override
  Future<void> hide() async => calls.add('hide');
  @override
  Future<void> focus() async => calls.add('focus');
  @override
  Future<void> minimize() async => calls.add('minimize');
  @override
  Future<void> toggleMaximize() async {}
  @override
  Future<void> setFullScreen(bool fullScreen) async =>
      calls.add('setFullScreen:$fullScreen');
  @override
  Future<void> startDragging() async {}
  @override
  Future<void> close() async => calls.add('close');
  @override
  Future<void> setAlwaysOnTop(bool alwaysOnTop) async {}
  @override
  Future<void> setSize({required double width, required double height}) async {}

  @override
  Future<void> setMinimumSize({
    required double width,
    required double height,
  }) async {}

  @override
  Future<List<DisplayWorkArea>> workAreas() async => const [];
  @override
  Future<bool> isVisible() async => true;
  @override
  Future<bool> isMaximized() async => false;
  @override
  Future<WindowBounds?> getBounds() async => null;
  @override
  Future<void> restoreBounds(WindowBounds bounds) async {}

  void Function()? closeRequested;

  @override
  void onCloseRequested(void Function() handler) => closeRequested = handler;
}

class _RecordingTray implements TrayService {
  final List<String> calls = [];
  bool timerRunning = false;
  bool lockEnabled = false;
  bool inMiniMode = false;
  String? tooltip;
  bool disposed = false;

  void Function()? onOpenApp;
  void Function()? onTogglePomodoro;
  void Function()? onQuickCheckin;
  void Function()? onToggleMiniMode;
  void Function()? onLockNow;
  void Function()? onQuit;

  @override
  bool get isSupported => true;

  @override
  Future<void> initialize({
    required void Function() onOpenApp,
    required void Function() onTogglePomodoro,
    required void Function() onQuickCheckin,
    required void Function() onToggleMiniMode,
    required void Function() onLockNow,
    required void Function() onQuit,
  }) async {
    this.onOpenApp = onOpenApp;
    this.onTogglePomodoro = onTogglePomodoro;
    this.onQuickCheckin = onQuickCheckin;
    this.onToggleMiniMode = onToggleMiniMode;
    this.onLockNow = onLockNow;
    this.onQuit = onQuit;
    calls.add('initialize');
  }

  @override
  Future<void> updateTooltip(String tooltip) async => this.tooltip = tooltip;

  @override
  Future<void> updateState({
    required bool timerRunning,
    required bool lockEnabled,
    required bool inMiniMode,
  }) async {
    this.timerRunning = timerRunning;
    this.lockEnabled = lockEnabled;
    this.inMiniMode = inMiniMode;
  }

  @override
  Future<void> notifyFallback({required String title, required String body}) async {}

  @override
  Future<void> dispose() async => disposed = true;
}

void main() {
  late _RecordingWindow window;
  late _RecordingTray tray;
  late List<String> appCalls;
  late int closeChoiceSaves;
  late int notices;

  DesktopShellController build() {
    final controller = DesktopShellController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        window: window,
        tray: tray,
      ),
      onOpenCheckin: () => appCalls.add('checkin'),
      onTogglePomodoro: () => appCalls.add('pomodoro'),
      onToggleMiniMode: () => appCalls.add('mini'),
      onLockNow: () => appCalls.add('lock'),
      onQuit: () => appCalls.add('quit'),
      isLockEnabled: () => false,
      isTimerRunning: () => false,
      readTaskText: () => null,
      readRemainingSeconds: () => 0,
      saveCloseToTrayChoice: () async => closeChoiceSaves++,
    );
    controller.onShowCloseNotice(() => notices++);
    return controller;
  }

  setUp(() {
    window = _RecordingWindow();
    tray = _RecordingTray();
    appCalls = [];
    closeChoiceSaves = 0;
    notices = 0;
  });

  test('initializing wires the tray rows to the app actions', () async {
    final controller = build();

    await controller.initialize();
    tray.onQuickCheckin!();
    tray.onLockNow!();

    expect(tray.calls, contains('initialize'));
    expect(appCalls, ['checkin', 'lock']);
  });

  test('the tray says it is ready when no timer runs', () async {
    final controller = build();

    await controller.initialize();

    expect(tray.tooltip, contains('جاهز'));
  });

  test('opening from the tray shows and focuses the window', () async {
    final controller = build();
    await controller.initialize();

    tray.onOpenApp!();
    await Future<void>.delayed(Duration.zero);

    expect(window.calls, containsAllInOrder(['show', 'focus']));
  });

  test('closing hides the window and explains it once', () async {
    final controller = build();
    await controller.initialize();

    final hidden = await controller.handleCloseRequest();
    final hiddenAgain = await controller.handleCloseRequest();

    expect(hidden, isTrue);
    expect(hiddenAgain, isTrue);
    expect(window.calls.where((c) => c == 'hide').length, 2);
    expect(notices, 1);
    expect(closeChoiceSaves, 1);
    expect(appCalls, isNot(contains('quit')));
  });

  test('a user who turned close-to-tray off gets a real quit', () async {
    final controller = build();
    await controller.initialize();
    controller.setCloseToTray(false);

    final hidden = await controller.handleCloseRequest();

    expect(hidden, isFalse);
    expect(window.calls, isNot(contains('hide')));
    expect(appCalls, ['quit']);
    expect(tray.disposed, isTrue);
  });

  test('quitting disposes the tray and hands control back', () async {
    final controller = build();
    await controller.initialize();

    await controller.quit();

    expect(tray.disposed, isTrue);
    expect(appCalls, ['quit']);
  });

  test('the window close request goes through the shell decision', () async {
    final controller = build();
    await controller.initialize();

    window.closeRequested!();
    await Future<void>.delayed(Duration.zero);

    // Close-to-tray is the default, so the window hides instead of quitting.
    expect(window.calls, contains('hide'));
    expect(appCalls, isNot(contains('quit')));
  });

  test('the tooltip follows the timer while it runs', () async {
    final controller = build();
    var running = false;
    var remaining = 0;
    final ticking = DesktopShellController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        window: window,
        tray: tray,
      ),
      onOpenCheckin: () {},
      onTogglePomodoro: () {},
      onToggleMiniMode: () {},
      onLockNow: () {},
      onQuit: () {},
      isLockEnabled: () => false,
      isTimerRunning: () => running,
      readTaskText: () => null,
      readRemainingSeconds: () => remaining,
      saveCloseToTrayChoice: () async {},
    );
    addTearDown(ticking.dispose);
    addTearDown(controller.dispose);
    await ticking.initialize();

    running = true;
    remaining = 65;
    await Future<void>.delayed(const Duration(milliseconds: 1100));

    expect(tray.tooltip, contains('01:05'));
  });

  test('a launch flag reaches initialize without starting anything else',
      () async {
    final controller = build();

    await controller.initialize(
      launch: const DesktopLaunchArgs(minimized: true),
    );

    expect(window.calls, contains('initialize'));
    expect(appCalls, isEmpty);
  });
}
