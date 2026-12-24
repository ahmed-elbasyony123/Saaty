import '../services/database_service.dart';
import '../services/settings_service.dart';
import 'android/android_file_transfer_adapter.dart';
import 'android/android_google_calendar_auth_adapter.dart';
import 'android/android_keep_awake_adapter.dart';
import 'android/android_notification_transport.dart';
import 'desktop/desktop_file_transfer_adapter.dart';
import 'desktop/desktop_google_calendar_auth_adapter.dart';
import 'desktop/desktop_keep_awake_adapter.dart';
import 'desktop/desktop_notification_transport.dart';
import 'desktop/desktop_shell_adapters.dart';
import 'app_data_store.dart';
import 'cloud_sync_gateway.dart';
import 'desktop_shell.dart';
import 'feedback_gateway.dart';
import 'file_transfer_adapter.dart';
import 'flutter_secure_secret_store.dart';
import 'google_calendar_auth_adapter.dart';
import 'keep_awake_adapter.dart';
import 'notification_transport.dart';
import 'platform_capabilities.dart';
import 'reminder_gateway.dart';
import 'secure_secret_store.dart';
import 'settings_store.dart';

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

  /// Data services. Coordinators take these from here instead of reaching for
  /// the `*.instance` singletons, which is what makes them testable.
  final AppDataStore data;
  final SettingsStore settings;
  final CloudSyncGateway cloudSync;
  final ReminderGateway reminders;
  final HapticsGateway haptics;
  final SoundGateway sound;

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
    required this.data,
    required this.settings,
    required this.cloudSync,
    required this.reminders,
    required this.haptics,
    required this.sound,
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
    AppDataStore? data,
    SettingsStore? settings,
    CloudSyncGateway? cloudSync,
    ReminderGateway? reminders,
    HapticsGateway? haptics,
    SoundGateway? sound,
  }) {
    final dataStore = data ?? DatabaseService.instance;
    final settingsStore = settings ?? SettingsService();
    final syncGateway = cloudSync ?? const SupabaseCloudSyncGateway();
    final reminderGateway = reminders ?? const SystemReminderGateway();
    final hapticsGateway = haptics ?? const SystemHapticsGateway();
    final soundGateway = sound ?? const SystemSoundGateway();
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
        data: dataStore,
        settings: settingsStore,
        cloudSync: syncGateway,
        reminders: reminderGateway,
        haptics: hapticsGateway,
        sound: soundGateway,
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
        data: dataStore,
        settings: settingsStore,
        cloudSync: syncGateway,
        reminders: reminderGateway,
        haptics: hapticsGateway,
        sound: soundGateway,
      );
    }

    return AppDependencies.fake(
      capabilities: capabilities,
      keepAwake: keepAwake,
      notifications: notifications,
      window: window,
      tray: tray,
      startup: startup,
      miniMode: miniMode,
      files: files,
      calendarAuth: calendarAuth,
      secrets: secrets,
      data: data,
      settings: settings,
      cloudSync: cloudSync,
      reminders: reminders,
      haptics: haptics,
      sound: sound,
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
    AppDataStore? data,
    SettingsStore? settings,
    CloudSyncGateway? cloudSync,
    ReminderGateway? reminders,
    HapticsGateway? haptics,
    SoundGateway? sound,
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
      data: data ?? InMemoryAppDataStore(),
      settings: settings ?? InMemorySettingsStore(),
      cloudSync: cloudSync ?? const NoopCloudSyncGateway(),
      reminders: reminders ?? RecordingReminderGateway(),
      haptics: haptics ?? NoopHapticsGateway(),
      sound: sound ?? NoopSoundGateway(),
    );
  }

  static AppDependencies? _current;

  static AppDependencies get current =>
      _current ??= AppDependencies.forCapabilities(PlatformCapabilities.current());

  static set current(AppDependencies deps) => _current = deps;

  static void resetForTest() => _current = null;
}
