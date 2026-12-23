import 'android/android_file_transfer_adapter.dart';
import 'android/android_google_calendar_auth_adapter.dart';
import 'android/android_keep_awake_adapter.dart';
import 'android/android_notification_transport.dart';
import 'desktop/desktop_file_transfer_adapter.dart';
import 'desktop/desktop_google_calendar_auth_adapter.dart';
import 'desktop/desktop_keep_awake_adapter.dart';
import 'desktop/desktop_notification_transport.dart';
import 'desktop/desktop_shell_adapters.dart';
import 'desktop_shell.dart';
import 'file_transfer_adapter.dart';
import 'flutter_secure_secret_store.dart';
import 'google_calendar_auth_adapter.dart';
import 'keep_awake_adapter.dart';
import 'notification_transport.dart';
import 'platform_capabilities.dart';
import 'secure_secret_store.dart';

/// Lightweight composition root wiring [PlatformCapabilities] and the 6 seam
/// adapters with zero DI framework.
class AppDependencies {
  final PlatformCapabilities capabilities;
  final KeepAwakeAdapter keepAwake;
  final NotificationTransport notifications;
  final WindowService window;
  final TrayService tray;
  final StartupService startup;
  final MiniModeController miniMode;
  final FileTransferAdapter files;
  final GoogleCalendarAuthAdapter calendarAuth;
  final SecureSecretStore secrets;

  const AppDependencies({
    required this.capabilities,
    required this.keepAwake,
    required this.notifications,
    required this.window,
    required this.tray,
    required this.startup,
    required this.miniMode,
    required this.files,
    required this.calendarAuth,
    required this.secrets,
  });

  factory AppDependencies.forCapabilities(
    PlatformCapabilities capabilities, {
    KeepAwakeAdapter? keepAwake,
    NotificationTransport? notifications,
    WindowService? window,
    TrayService? tray,
    StartupService? startup,
    MiniModeController? miniMode,
    FileTransferAdapter? files,
    GoogleCalendarAuthAdapter? calendarAuth,
    SecureSecretStore? secrets,
  }) {
    if (capabilities.isAndroid) {
      return AppDependencies(
        capabilities: capabilities,
        keepAwake: keepAwake ?? AndroidKeepAwakeAdapter(),
        notifications: notifications ?? AndroidNotificationTransport(),
        window: window ?? NoopWindowService(),
        tray: tray ?? NoopTrayService(),
        startup: startup ?? NoopStartupService(),
        miniMode: miniMode ?? NoopMiniModeController(),
        files: files ?? AndroidFileTransferAdapter(),
        calendarAuth: calendarAuth ?? AndroidGoogleCalendarAuthAdapter(),
        secrets: secrets ?? FlutterSecureSecretStore(),
      );
    }

    if (capabilities.isDesktop) {
      return AppDependencies(
        capabilities: capabilities,
        keepAwake: keepAwake ?? DesktopKeepAwakeAdapter(),
        notifications: notifications ?? DesktopNotificationTransport(),
        window: window ?? DesktopWindowService(),
        tray: tray ?? DesktopTrayService(),
        startup: startup ?? DesktopStartupService(),
        miniMode: miniMode ?? DesktopMiniModeController(),
        files: files ?? DesktopFileTransferAdapter(),
        calendarAuth: calendarAuth ?? DesktopGoogleCalendarAuthAdapter(),
        secrets: secrets ?? FlutterSecureSecretStore(),
      );
    }

    return AppDependencies(
      capabilities: capabilities,
      keepAwake: keepAwake ?? NoopKeepAwakeAdapter(),
      notifications: notifications ?? NoopNotificationTransport(),
      window: window ?? NoopWindowService(),
      tray: tray ?? NoopTrayService(),
      startup: startup ?? NoopStartupService(),
      miniMode: miniMode ?? NoopMiniModeController(),
      files: files ?? NoopFileTransferAdapter(),
      calendarAuth: calendarAuth ?? NoopGoogleCalendarAuthAdapter(),
      secrets: secrets ?? InMemorySecretStore(),
    );
  }

  /// Pure-Dart fake graph for tests (never touches native channels/plugins).
  factory AppDependencies.fake({
    PlatformCapabilities capabilities = const PlatformCapabilities.windows(),
    KeepAwakeAdapter? keepAwake,
    NotificationTransport? notifications,
    WindowService? window,
    TrayService? tray,
    StartupService? startup,
    MiniModeController? miniMode,
    FileTransferAdapter? files,
    GoogleCalendarAuthAdapter? calendarAuth,
    SecureSecretStore? secrets,
  }) {
    return AppDependencies(
      capabilities: capabilities,
      keepAwake: keepAwake ?? NoopKeepAwakeAdapter(),
      notifications: notifications ?? NoopNotificationTransport(),
      window: window ?? NoopWindowService(),
      tray: tray ?? NoopTrayService(),
      startup: startup ?? NoopStartupService(),
      miniMode: miniMode ?? NoopMiniModeController(),
      files: files ?? NoopFileTransferAdapter(),
      calendarAuth: calendarAuth ?? NoopGoogleCalendarAuthAdapter(),
      secrets: secrets ?? InMemorySecretStore(),
    );
  }

  static AppDependencies? _current;

  static AppDependencies get current =>
      _current ??= AppDependencies.forCapabilities(PlatformCapabilities.current());

  static set current(AppDependencies deps) => _current = deps;

  static void resetForTest() => _current = null;
}
