import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/desktop/desktop_startup_service.dart';
import 'package:saaty_journal/platform/desktop/desktop_tray_service.dart';

class _FakeTrayDriver implements TrayDriver {
  String? icon;
  String? tooltip;
  List<TrayMenuEntry> menu = const [];
  void Function()? leftClick;
  void Function()? rightClick;
  void Function(String id)? menuClick;
  int setMenuCalls = 0;
  int popUpMenuCalls = 0;
  bool disposed = false;

  @override
  Future<void> setIcon(String assetPath) async => icon = assetPath;

  @override
  Future<void> setTooltip(String value) async => tooltip = value;

  @override
  Future<void> setMenu(List<TrayMenuEntry> entries) async {
    setMenuCalls++;
    menu = entries;
  }

  @override
  Future<void> popUpMenu() async => popUpMenuCalls++;

  @override
  void onLeftClick(void Function() handler) => leftClick = handler;

  @override
  void onRightClick(void Function() handler) => rightClick = handler;

  @override
  void onMenuClick(void Function(String id) handler) => menuClick = handler;

  @override
  Future<void> dispose() async => disposed = true;
}

class _FakeStartupDriver implements StartupDriver {
  bool enabled = false;
  String? appName;
  List<String> args = const [];

  @override
  Future<void> setup({required String appName, required List<String> args}) async {
    this.appName = appName;
    this.args = args;
  }

  @override
  Future<void> enable() async => enabled = true;

  @override
  Future<void> disable() async => enabled = false;

  @override
  Future<bool> isEnabled() async => enabled;
}

void main() {
  group('tray menu', () {
    test('carries the actions that ship with the shell', () {
      final ids = DesktopTrayService.menuEntries(lockEnabled: true)
          .map((e) => e.id)
          .toList();
      expect(ids, contains(DesktopTrayService.openApp));
      expect(ids, contains(DesktopTrayService.quickCheckin));
      expect(ids, contains(DesktopTrayService.lockNow));
      expect(ids, contains(DesktopTrayService.quit));
    });

    test('Pomodoro and Mini Mode wait for the timer ticket', () {
      final ids = DesktopTrayService.menuEntries(lockEnabled: true)
          .map((e) => e.id)
          .toList();
      // A Start button that cannot keep ticking would be worse than no button.
      expect(ids, isNot(contains(DesktopTrayService.togglePomodoro)));
      expect(ids, isNot(contains(DesktopTrayService.toggleMiniMode)));
    });

    test('Lock Now is absent while the app lock is off', () {
      final ids = DesktopTrayService.menuEntries(lockEnabled: false)
          .map((e) => e.id)
          .toList();
      expect(ids, isNot(contains(DesktopTrayService.lockNow)));
    });
  });

  group('tray service', () {
    Future<DesktopTrayService> build(
      _FakeTrayDriver driver,
      List<String> calls,
    ) async {
      final service = DesktopTrayService(driver: driver, isSupported: true);
      await service.initialize(
        onOpenApp: () => calls.add('open'),
        onTogglePomodoro: () => calls.add('pomodoro'),
        onQuickCheckin: () => calls.add('checkin'),
        onToggleMiniMode: () => calls.add('mini'),
        onLockNow: () => calls.add('lock'),
        onQuit: () => calls.add('quit'),
      );
      return service;
    }

    test('a left click opens the app', () async {
      final driver = _FakeTrayDriver();
      final calls = <String>[];
      await build(driver, calls);

      driver.leftClick!();

      expect(calls, ['open']);
      expect(driver.icon, isNotNull);
    });

    test('each menu row runs its own action', () async {
      final driver = _FakeTrayDriver();
      final calls = <String>[];
      await build(driver, calls);

      driver.menuClick!(DesktopTrayService.togglePomodoro);
      driver.menuClick!(DesktopTrayService.quickCheckin);
      driver.menuClick!(DesktopTrayService.toggleMiniMode);
      driver.menuClick!(DesktopTrayService.lockNow);
      driver.menuClick!(DesktopTrayService.quit);

      expect(calls, ['pomodoro', 'checkin', 'mini', 'lock', 'quit']);
    });

    test('a state change republishes the menu, a repeat does not', () async {
      final driver = _FakeTrayDriver();
      await build(driver, <String>[]);
      final initial = driver.menu;

      await service(driver).updateState(
        timerRunning: true,
        lockEnabled: true,
        inMiniMode: false,
      );
      expect(driver.menu, isNot(initial));
      expect(
        driver.menu.map((e) => e.id),
        contains(DesktopTrayService.lockNow),
      );
    });

    test('a right click refreshes and pops up the context menu', () async {
      final driver = _FakeTrayDriver();
      await build(driver, <String>[]);
      final before = driver.setMenuCalls;

      driver.rightClick!();
      await Future<void>.delayed(Duration.zero);

      expect(driver.setMenuCalls, greaterThan(before));
      expect(driver.popUpMenuCalls, 1);
    });

    test('the tooltip reaches the driver', () async {
      final driver = _FakeTrayDriver();
      final service = await build(driver, <String>[]);

      await service.updateTooltip('ساعتي • 12:34 متبقي');

      expect(driver.tooltip, contains('12:34'));
    });
  });

  group('startup', () {
    test('enabling registers the app with --minimized', () async {
      final driver = _FakeStartupDriver();
      final service =
          DesktopStartupService(driver: driver, isSupported: true, appName: 'Saaty');

      await service.setEnabled(true);

      expect(driver.enabled, isTrue);
      expect(driver.appName, 'Saaty');
      expect(driver.args, ['--minimized']);
    });

    test('disabling removes it again', () async {
      final driver = _FakeStartupDriver()..enabled = true;
      final service =
          DesktopStartupService(driver: driver, isSupported: true);

      await service.setEnabled(false);

      expect(driver.enabled, isFalse);
    });

    test('the current state is readable', () async {
      final driver = _FakeStartupDriver()..enabled = true;
      final service =
          DesktopStartupService(driver: driver, isSupported: true);

      expect(await service.isEnabled(), isTrue);
    });

    test('an unsupported platform reports off and touches nothing', () async {
      final driver = _FakeStartupDriver();
      final service =
          DesktopStartupService(driver: driver, isSupported: false);

      expect(await service.isEnabled(), isFalse);
      await service.setEnabled(true);
      expect(driver.enabled, isFalse);
      expect(driver.appName, isNull);
    });
  });
}

DesktopTrayService service(_FakeTrayDriver driver) =>
    DesktopTrayService(driver: driver, isSupported: true);
