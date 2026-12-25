import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/desktop/desktop_shell_policy.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/desktop_shell.dart';
import 'package:saaty_journal/services/settings_sync_codec.dart';

const _primary = DisplayWorkArea(x: 0, y: 0, width: 1920, height: 1080);
const _secondary = DisplayWorkArea(x: 1920, y: 0, width: 1280, height: 1024);

void main() {
  _settingsRoundTripTests();

  group('window bounds', () {
    test('a first launch opens the default size, centered', () {
      final bounds = DesktopShellPolicy.resolve(
        saved: null,
        workAreas: const [_primary],
      );
      expect(bounds.width, DesktopShellPolicy.defaultWidth);
      expect(bounds.height, DesktopShellPolicy.defaultHeight);
      expect(bounds.x, (1920 - 1120) / 2);
      expect(bounds.y, (1080 - 760) / 2);
    });

    test('a saved position on a connected display is kept', () {
      final bounds = DesktopShellPolicy.resolve(
        saved: const WindowBounds(x: 100, y: 80, width: 1200, height: 800),
        workAreas: const [_primary],
      );
      expect(bounds.x, 100);
      expect(bounds.y, 80);
      expect(bounds.width, 1200);
      expect(bounds.height, 800);
    });

    test('a window saved on a second monitor reopens on that monitor', () {
      final bounds = DesktopShellPolicy.resolve(
        saved: const WindowBounds(x: 2000, y: 100, width: 1000, height: 700),
        workAreas: const [_primary, _secondary],
      );
      expect(bounds.x, 2000);
      expect(bounds.y, 100);
    });

    test('a window whose monitor is gone comes back centered on the primary',
        () {
      final bounds = DesktopShellPolicy.resolve(
        saved: const WindowBounds(x: 2000, y: 100, width: 1000, height: 700),
        workAreas: const [_primary],
      );
      // The ticket asks for the centered default here, not the stale size: the
      // window has no display to belong to any more.
      expect(bounds.width, DesktopShellPolicy.defaultWidth);
      expect(bounds.height, DesktopShellPolicy.defaultHeight);
      expect(bounds.x, (1920 - DesktopShellPolicy.defaultWidth) / 2);
      expect(bounds.y, (1080 - DesktopShellPolicy.defaultHeight) / 2);
    });

    test('a window pushed off the edge is pulled back inside', () {
      final bounds = DesktopShellPolicy.resolve(
        saved: const WindowBounds(x: 1800, y: 900, width: 1120, height: 760),
        workAreas: const [_primary],
      );
      expect(bounds.x + bounds.width, lessThanOrEqualTo(1920));
      expect(bounds.y + bounds.height, lessThanOrEqualTo(1080));
    });

    test('a window smaller than the layout supports is grown', () {
      final bounds = DesktopShellPolicy.resolve(
        saved: const WindowBounds(x: 10, y: 10, width: 400, height: 300),
        workAreas: const [_primary],
      );
      expect(bounds.width, DesktopShellPolicy.minWidth);
      expect(bounds.height, DesktopShellPolicy.minHeight);
    });

    test('a display smaller than the minimum wins over the minimum', () {
      const tiny = DisplayWorkArea(x: 0, y: 0, width: 800, height: 600);
      final bounds = DesktopShellPolicy.resolve(
        saved: const WindowBounds(x: 0, y: 0, width: 1120, height: 760),
        workAreas: const [tiny],
      );
      expect(bounds.width, 800);
      expect(bounds.height, 600);
      expect(bounds.x, 0);
      expect(bounds.y, 0);
    });
  });

  group('close behaviour', () {
    test('close minimizes to the tray by default', () {
      expect(
        DesktopShellPolicy.closeAction(closeToTrayEnabled: true),
        DesktopCloseAction.minimizeToTray,
      );
    });

    test('a user who turned it off gets a real quit', () {
      expect(
        DesktopShellPolicy.closeAction(closeToTrayEnabled: false),
        DesktopCloseAction.quit,
      );
    });

    test('the explanation is shown once, and only while it applies', () {
      expect(
        DesktopShellPolicy.shouldShowCloseToTrayNotice(
          closeToTrayEnabled: true,
          noticeAlreadyShown: false,
        ),
        isTrue,
      );
      expect(
        DesktopShellPolicy.shouldShowCloseToTrayNotice(
          closeToTrayEnabled: true,
          noticeAlreadyShown: true,
        ),
        isFalse,
      );
      expect(
        DesktopShellPolicy.shouldShowCloseToTrayNotice(
          closeToTrayEnabled: false,
          noticeAlreadyShown: false,
        ),
        isFalse,
      );
    });
  });

  group('launch flags', () {
    test('--minimized starts in the tray', () {
      expect(DesktopLaunchArgs.parse(const ['--minimized']).minimized, isTrue);
      expect(DesktopLaunchArgs.parse(const ['--minimized']).quit, isFalse);
    });

    test('--quit asks a running instance to shut down', () {
      final args = DesktopLaunchArgs.parse(const ['--quit']);
      expect(args.quit, isTrue);
      expect(args.minimized, isFalse);
    });

    test('no flags means a normal launch', () {
      final args = DesktopLaunchArgs.parse(const []);
      expect(args.minimized, isFalse);
      expect(args.quit, isFalse);
    });

    test('an unrelated flag is not mistaken for one of ours', () {
      final args = DesktopLaunchArgs.parse(const ['--minimize', 'saaty://room/AB12']);
      expect(args.minimized, isFalse);
    });
  });

  group('tray tooltip', () {
    test('carries the countdown while the timer runs', () {
      expect(
        DesktopShellPolicy.trayTooltip(
          timerRunning: true,
          remainingSeconds: 754,
        ),
        contains('12:34'),
      );
    });

    test('says it is ready when nothing is running', () {
      expect(
        DesktopShellPolicy.trayTooltip(timerRunning: false, remainingSeconds: 0),
        contains('جاهز'),
      );
    });

    test('shows the task when there is one, and nothing when there is not', () {
      expect(
        DesktopShellPolicy.trayTooltip(
          timerRunning: true,
          remainingSeconds: 60,
          taskText: '  مراجعة  ',
        ),
        contains('مراجعة'),
      );
      expect(
        DesktopShellPolicy.trayTooltip(
          timerRunning: true,
          remainingSeconds: 60,
          taskText: '   ',
        ).endsWith('• '),
        isFalse,
      );
    });

    test('a session past its end shows the count-up, not 00:00', () {
      final tooltip = DesktopShellPolicy.trayTooltip(
        timerRunning: true,
        remainingSeconds: -271,
      );

      expect(tooltip, contains('+04:31'));
      expect(tooltip, contains('إضافي'));
      expect(tooltip, isNot(contains('00:00')));
      expect(tooltip, isNot(contains('متبقي')));
    });
  });
}

void _settingsRoundTripTests() {
  group('desktop settings', () {
    test('close-to-tray defaults on, launch at startup defaults off', () {
      final settings = AppSettings();
      expect(settings.closeToTray, isTrue);
      expect(settings.launchAtStartup, isFalse);
    });

    test('both survive a save and load', () {
      final saved = AppSettings(closeToTray: false, launchAtStartup: true);
      final back = AppSettings.fromJson(saved.toJson());
      expect(back.closeToTray, isFalse);
      expect(back.launchAtStartup, isTrue);
    });

    test('both stay on the device: they are not synced prefs', () {
      for (final field in ['closeToTray', 'launchAtStartup']) {
        expect(SettingsSyncCodec.bucketOf(field), SettingsSyncBucket.deviceLocal);
      }
    });
  });
}
