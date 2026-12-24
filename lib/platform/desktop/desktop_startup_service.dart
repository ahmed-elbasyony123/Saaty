import 'dart:io';

import 'package:launch_at_startup/launch_at_startup.dart';

import '../../services/app_log.dart';
import '../desktop_shell.dart';

/// The launch-at-startup plugin, behind a seam so the toggle can be tested
/// without touching the registry.
abstract class StartupDriver {
  Future<void> setup({required String appName, required List<String> args});
  Future<void> enable();
  Future<void> disable();
  Future<bool> isEnabled();
}

class LaunchAtStartupDriver implements StartupDriver {
  @override
  Future<void> setup({required String appName, required List<String> args}) async {
    launchAtStartup.setup(
      appName: appName,
      appPath: Platform.resolvedExecutable,
      args: args,
    );
  }

  @override
  Future<void> enable() => launchAtStartup.enable();

  @override
  Future<void> disable() => launchAtStartup.disable();

  @override
  Future<bool> isEnabled() => launchAtStartup.isEnabled();
}

/// Opt-in launch at startup.
///
/// The startup entry passes `--minimized`, so an automatic start goes straight
/// to the tray instead of throwing a window at someone who just logged in.
class DesktopStartupService implements StartupService {
  DesktopStartupService({
    StartupDriver? driver,
    bool? isSupported,
    String appName = 'Saaty',
  })  : _driver = driver ?? LaunchAtStartupDriver(),
        _isSupported = isSupported,
        _appName = appName;

  final StartupDriver _driver;
  final bool? _isSupported;
  final String _appName;

  bool _setup = false;

  @override
  bool get isSupported => _isSupported ?? Platform.isWindows;

  Future<void> _ensureSetup() async {
    if (_setup || !isSupported) return;
    await _driver.setup(appName: _appName, args: const ['--minimized']);
    _setup = true;
  }

  @override
  Future<bool> isEnabled() async {
    if (!isSupported) return false;
    try {
      await _ensureSetup();
      return await _driver.isEnabled();
    } catch (e, st) {
      logError('startupIsEnabled', e, st);
      return false;
    }
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    if (!isSupported) return;
    try {
      await _ensureSetup();
      if (enabled) {
        await _driver.enable();
      } else {
        await _driver.disable();
      }
    } catch (e, st) {
      logError('startupSetEnabled', e, st);
    }
  }
}
