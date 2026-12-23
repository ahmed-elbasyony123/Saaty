import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/android/android_file_transfer_adapter.dart';
import 'package:saaty_journal/platform/android/android_google_calendar_auth_adapter.dart';
import 'package:saaty_journal/platform/android/android_keep_awake_adapter.dart';
import 'package:saaty_journal/platform/android/android_notification_transport.dart';
import 'package:saaty_journal/platform/desktop/desktop_file_transfer_adapter.dart';
import 'package:saaty_journal/platform/desktop/desktop_google_calendar_auth_adapter.dart';
import 'package:saaty_journal/platform/desktop/desktop_keep_awake_adapter.dart';
import 'package:saaty_journal/platform/desktop/desktop_notification_transport.dart';
import 'package:saaty_journal/platform/desktop/desktop_shell_adapters.dart';
import 'package:saaty_journal/platform/flutter_secure_secret_store.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/google_calendar_sync_service.dart';
import 'package:saaty_journal/services/haptic_service.dart';
import 'package:saaty_journal/services/hard_mode_service.dart';
import 'package:saaty_journal/services/security_service.dart';

class _RecordingKeepAwakeAdapter extends KeepAwakeAdapter {
  final List<bool> calls = [];

  @override
  Future<void> setEnabled(bool enabled) async {
    calls.add(enabled);
  }
}

void main() {
  tearDown(() {
    AppDependencies.resetForTest();
  });

  group('PlatformCapabilities', () {
    test('desktop disables all mobile-only capabilities and enables desktop ones', () {
      for (final caps in const [
        PlatformCapabilities.windows(),
        PlatformCapabilities.macOS(),
        PlatformCapabilities.linux(),
      ]) {
        expect(caps.isDesktop, isTrue);
        expect(caps.isAndroid, isFalse);
        expect(caps.isMobile, isFalse);
        expect(caps.supportsKeepAwake, isTrue);

        // Mobile-only must all be false on desktop.
        expect(caps.supportsOverlayPermission, isFalse);
        expect(caps.supportsHaptics, isFalse);
        expect(caps.supportsFlipToFocus, isFalse);
        expect(caps.supportsHardMode, isFalse);
        expect(caps.supportsForegroundTimerService, isFalse);
        expect(caps.supportsHomeWidgets, isFalse);
        expect(caps.supportsScreenPinning, isFalse);
        expect(caps.supportsVoiceDictation, isFalse);
        expect(caps.supportsBiometrics, isFalse);
        expect(caps.supportsWatchMode, isFalse);
        expect(caps.supportsBatteryLevel, isFalse);

        // Desktop-only must be true.
        expect(caps.supportsSystemTray, isTrue);
        expect(caps.supportsMiniMode, isTrue);
        expect(caps.supportsStartupToggle, isTrue);
        expect(caps.supportsNativeFileDialogs, isTrue);
        expect(caps.supportsDesktopWindowControls, isTrue);
      }
    });

    test('android enables mobile-only capabilities and disables desktop ones', () {
      const caps = PlatformCapabilities.android();
      expect(caps.isAndroid, isTrue);
      expect(caps.isDesktop, isFalse);
      expect(caps.supportsKeepAwake, isTrue);

      expect(caps.supportsOverlayPermission, isTrue);
      expect(caps.supportsHaptics, isTrue);
      expect(caps.supportsFlipToFocus, isTrue);
      expect(caps.supportsHardMode, isTrue);
      expect(caps.supportsForegroundTimerService, isTrue);
      expect(caps.supportsHomeWidgets, isTrue);
      expect(caps.supportsScreenPinning, isTrue);
      expect(caps.supportsVoiceDictation, isTrue);
      expect(caps.supportsBiometrics, isTrue);
      expect(caps.supportsWatchMode, isTrue);
      expect(caps.supportsBatteryLevel, isTrue);

      expect(caps.supportsSystemTray, isFalse);
      expect(caps.supportsMiniMode, isFalse);
      expect(caps.supportsStartupToggle, isFalse);
      expect(caps.supportsNativeFileDialogs, isFalse);
      expect(caps.supportsDesktopWindowControls, isFalse);
    });

    test('web disables both native mobile and native desktop capabilities', () {
      const caps = PlatformCapabilities.forTarget(
        targetPlatform: TargetPlatform.windows,
        isWeb: true,
      );
      expect(caps.isWeb, isTrue);
      expect(caps.isDesktop, isFalse);
      expect(caps.isWindows, isFalse);
      expect(caps.supportsKeepAwake, isFalse);
      expect(caps.supportsWatchMode, isFalse);
      expect(caps.supportsSystemTray, isFalse);
      expect(
        caps.shouldAutoActivateWatchMode(maxWidth: 200, maxHeight: 200),
        isFalse,
      );
    });

    test('Watch auto-breakpoint never triggers on desktop', () {
      const win = PlatformCapabilities.windows();
      expect(
        win.shouldAutoActivateWatchMode(maxWidth: 240, maxHeight: 240),
        isFalse,
      );
      expect(
        win.shouldAutoActivateWatchMode(maxWidth: 264, maxHeight: 368),
        isFalse,
      );
      expect(
        win.shouldAutoActivateWatchMode(maxWidth: 299, maxHeight: 339),
        isFalse,
      );

      const android = PlatformCapabilities.android();
      expect(
        android.shouldAutoActivateWatchMode(maxWidth: 299, maxHeight: 339),
        isTrue,
      );
      expect(
        android.shouldAutoActivateWatchMode(maxWidth: 300, maxHeight: 339),
        isFalse,
      );
      expect(
        android.shouldAutoActivateWatchMode(maxWidth: 299, maxHeight: 340),
        isFalse,
      );
    });

    test('effectiveHardMode forces false on desktop and preserves choice on android', () {
      expect(const PlatformCapabilities.windows().effectiveHardMode(true), isFalse);
      expect(const PlatformCapabilities.windows().effectiveHardMode(false), isFalse);
      expect(const PlatformCapabilities.macOS().effectiveHardMode(true), isFalse);
      expect(const PlatformCapabilities.android().effectiveHardMode(true), isTrue);
      expect(const PlatformCapabilities.android().effectiveHardMode(false), isFalse);
    });
  });

  group('KeepAwakeLease', () {
    test('activates once during focus and always releases on pause/stop/dispose/exit', () async {
      final adapter = _RecordingKeepAwakeAdapter();
      final lease = KeepAwakeLease(adapter);

      expect(lease.isHeld, isFalse);
      await lease.sync(shouldKeepAwake: true);
      await lease.sync(shouldKeepAwake: true); // idempotent
      expect(lease.isHeld, isTrue);
      expect(adapter.calls, [true]);

      await lease.release(); // pause/stop/dispose/exit
      await lease.release(); // idempotent
      expect(lease.isHeld, isFalse);
      expect(adapter.calls, [true, false]);

      // Re-acquire on resume
      await lease.sync(shouldKeepAwake: true);
      expect(lease.isHeld, isTrue);
      expect(adapter.calls, [true, false, true]);
    });
  });

  group('SecureSecretStore (InMemorySecretStore)', () {
    test('stores and clears e2ee, Google OAuth, and Notion credentials', () async {
      final store = InMemorySecretStore();
      await store.write(SecretKeys.e2eePassphrase, 'secret-pass');
      await store.write(SecretKeys.googleOAuthTokens, '{"refresh_token":"rt"}');
      await store.write(SecretKeys.notionToken, 'ntn_123');
      await store.write(SecretKeys.notionDatabaseId, 'db_456');

      expect(await store.read(SecretKeys.e2eePassphrase), 'secret-pass');
      expect(await store.read(SecretKeys.googleOAuthTokens), '{"refresh_token":"rt"}');
      expect(await store.read(SecretKeys.notionToken), 'ntn_123');
      expect(await store.read(SecretKeys.notionDatabaseId), 'db_456');

      await store.delete(SecretKeys.notionToken);
      expect(await store.read(SecretKeys.notionToken), isNull);
      expect(await store.read(SecretKeys.notionDatabaseId), 'db_456');

      await store.deleteAll();
      expect(store.snapshot(), isEmpty);
    });
  });

  group('AppDependencies composition root', () {
    test('wires desktop adapters for Windows without mobile adapters', () {
      final deps = AppDependencies.forCapabilities(
        const PlatformCapabilities.windows(),
      );
      expect(deps.keepAwake, isA<DesktopKeepAwakeAdapter>());
      expect(deps.notifications, isA<DesktopNotificationTransport>());
      expect(deps.window, isA<DesktopWindowService>());
      expect(deps.tray, isA<DesktopTrayService>());
      expect(deps.startup, isA<DesktopStartupService>());
      expect(deps.miniMode, isA<DesktopMiniModeController>());
      expect(deps.files, isA<DesktopFileTransferAdapter>());
      expect(deps.calendarAuth, isA<DesktopGoogleCalendarAuthAdapter>());
      expect(deps.secrets, isA<FlutterSecureSecretStore>());
      expect(deps.calendarAuth.isConfigured, isFalse);
    });

    test('wires Android adapters and no-op desktop shell units for Android', () {
      final deps = AppDependencies.forCapabilities(
        const PlatformCapabilities.android(),
      );
      expect(deps.keepAwake, isA<AndroidKeepAwakeAdapter>());
      expect(deps.notifications, isA<AndroidNotificationTransport>());
      expect(deps.window, isA<NoopWindowService>());
      expect(deps.tray, isA<NoopTrayService>());
      expect(deps.startup, isA<NoopStartupService>());
      expect(deps.miniMode, isA<NoopMiniModeController>());
      expect(deps.files, isA<AndroidFileTransferAdapter>());
      expect(deps.calendarAuth, isA<AndroidGoogleCalendarAuthAdapter>());
      expect(deps.calendarAuth.currentSession, isNull);
      expect(deps.calendarAuth.isSignedIn, isFalse);
      expect(deps.secrets, isA<FlutterSecureSecretStore>());
    });

    test('gates Android-only services safely on desktop', () async {
      final keepAwake = _RecordingKeepAwakeAdapter();
      AppDependencies.current = AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        keepAwake: keepAwake,
      );

      await HardModeService.setKeepScreenOn(true);
      await HardModeService.setKeepScreenOn(false);
      expect(keepAwake.calls, [true, false]);

      expect(await HardModeService.startScreenPinning(), isFalse);
      expect(await HardModeService.isScreenInteractive(), isTrue);
      expect(await HardModeService.getBatteryLevel(), isNull);
      expect(
        await HardModeService.startForegroundTimer(
          endTimeEpochMs: 123456,
          title: 't',
          body: 'b',
        ),
        isFalse,
      );
      expect(await HardModeService.canDrawOverlays(), isFalse);
      expect(await HardModeService.requestOverlayPermission(), isFalse);
      expect(await HardModeService.showOverlayCheckin(hour: 10), isFalse);
      expect(
        await HardModeService.scheduleOverlayCheckins(
          startHour: 8,
          endHour: 22,
          intervalHours: 1,
        ),
        isFalse,
      );
      expect(await SecurityService.authenticateWithBiometrics(), isFalse);

      await HapticService.instance.load();
      expect(HapticService.instance.enabled, isFalse);
      await HapticService.instance.setEnabled(true);
      expect(HapticService.instance.enabled, isFalse);

      expect(GoogleCalendarSyncService.instance.isSignedIn, isFalse);
      expect(GoogleCalendarSyncService.instance.currentUser, isNull);
    });
  });

  group('Hard import invariant', () {
    test('zero Platform.is* checks or direct platform-plugin imports outside lib/platform/', () {
      final forbiddenPatterns = <String, RegExp>{
        'Platform.is*': RegExp(r'\bPlatform\.is[A-Z]\w*'),
        'wakelock_plus': RegExp(r'''import\s+['"]package:wakelock_plus/'''),
        'window_manager': RegExp(r'''import\s+['"]package:window_manager/'''),
        'tray_manager': RegExp(r'''import\s+['"]package:tray_manager/'''),
        'launch_at_startup': RegExp(r'''import\s+['"]package:launch_at_startup/'''),
        'google_sign_in': RegExp(r'''import\s+['"]package:google_sign_in/'''),
        'flutter_secure_storage':
            RegExp(r'''import\s+['"]package:flutter_secure_storage/'''),
        'share_plus': RegExp(r'''import\s+['"]package:share_plus/'''),
      };

      final violations = <String>[];
      final libDir = Directory('lib');
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final normalized = entity.path.replaceAll('\\', '/');
        if (normalized.startsWith('lib/platform/')) continue;
        final content = entity.readAsStringSync();
        for (final entry in forbiddenPatterns.entries) {
          if (entry.value.hasMatch(content)) {
            violations.add('$normalized uses forbidden ${entry.key}');
          }
        }
      }

      expect(violations, isEmpty, reason: violations.join('\n'));
    });
  });
}
