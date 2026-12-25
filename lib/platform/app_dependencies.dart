import '../services/active_session_service.dart';
import '../services/database_service.dart';
import '../services/google_calendar_sync_service.dart';
import '../services/settings_service.dart';
import 'android/android_file_transfer_adapter.dart';
import 'android/android_google_calendar_auth_adapter.dart';
import 'android/android_google_id_token_provider.dart';
import 'android/android_keep_awake_adapter.dart';
import 'android/android_notification_transport.dart';
import 'calendar_gateway.dart';
import 'clerk_session_gateway.dart';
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
import 'google_id_token_provider.dart';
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
  final GoogleIdTokenProvider googleIdToken;
  final SecureSecretStore secrets;

  /// Data services. Coordinators take these from here instead of reaching for
  /// the `*.instance` singletons, which is what makes them testable.
  final AppDataStore data;
  final SettingsStore settings;
  final CloudSyncGateway cloudSync;
  final ReminderGateway reminders;
  final HapticsGateway haptics;
  final SoundGateway sound;
  final CalendarGateway calendar;
  final ClerkSessionGateway clerk;

  /// Cross-device live Pomodoro service. Null in pure-Dart unit test fakes
  /// that do not exercise multi-device sync.
  final ActiveSessionService? activeSession;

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
    this.googleIdToken = const NoopGoogleIdTokenProvider(),
    required this.secrets,
    required this.data,
    required this.settings,
    required this.cloudSync,
    required this.reminders,
    required this.haptics,
    required this.sound,
    required this.calendar,
    required this.clerk,
    this.activeSession,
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
    GoogleIdTokenProvider? googleIdToken,
    SecureSecretStore? secrets,
    AppDataStore? data,
    SettingsStore? settings,
    CloudSyncGateway? cloudSync,
    ReminderGateway? reminders,
    HapticsGateway? haptics,
    SoundGateway? sound,
    CalendarGateway? calendar,
    ClerkSessionGateway? clerk,
    ActiveSessionService? activeSession,
  }) {
    final dataStore = data ?? DatabaseService.instance;
    final settingsStore = settings ?? SettingsService();
    final syncGateway = cloudSync ?? const SupabaseCloudSyncGateway();
    final reminderGateway = reminders ?? const SystemReminderGateway();
    final hapticsGateway = haptics ?? const SystemHapticsGateway();
    final soundGateway = sound ?? const SystemSoundGateway();
    final calendarGateway = calendar ?? GoogleCalendarSyncService.instance;
    final clerkGateway = clerk ?? const SystemClerkSessionGateway();
    final activeSessionService =
        activeSession ?? ActiveSessionService.supabase(clerk: clerkGateway);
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
        googleIdToken: googleIdToken ?? AndroidGoogleIdTokenProvider(),
        secrets: secrets ?? FlutterSecureSecretStore(),
        data: dataStore,
        settings: settingsStore,
        cloudSync: syncGateway,
        reminders: reminderGateway,
        haptics: hapticsGateway,
        sound: soundGateway,
        calendar: calendarGateway,
        clerk: clerkGateway,
        activeSession: activeSessionService,
      );
    }

    if (capabilities.isDesktop) {
      final windowService = window ?? DesktopWindowService();
      final secretStore = secrets ?? FlutterSecureSecretStore();
      return AppDependencies(
        capabilities: capabilities,
        keepAwake: keepAwake ?? DesktopKeepAwakeAdapter(),
        notifications: notifications ?? DesktopNotificationTransport(),
        window: windowService,
        tray: tray ?? DesktopTrayService(),
        startup: startup ?? DesktopStartupService(),
        miniMode:
            miniMode ?? DesktopMiniModeController(window: windowService),
        files: files ?? DesktopFileTransferAdapter(),
        calendarAuth:
            calendarAuth ??
            DesktopGoogleCalendarAuthAdapter(secrets: secretStore),
        googleIdToken: googleIdToken ?? const NoopGoogleIdTokenProvider(),
        secrets: secretStore,
        data: dataStore,
        settings: settingsStore,
        cloudSync: syncGateway,
        reminders: reminderGateway,
        haptics: hapticsGateway,
        sound: soundGateway,
        calendar: calendarGateway,
        clerk: clerkGateway,
        activeSession: activeSessionService,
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
      googleIdToken: googleIdToken,
      secrets: secrets,
      data: data,
      settings: settings,
      cloudSync: cloudSync,
      reminders: reminders,
      haptics: haptics,
      sound: sound,
      calendar: calendar,
      clerk: clerk,
      activeSession: activeSession,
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
    GoogleIdTokenProvider? googleIdToken,
    SecureSecretStore? secrets,
    AppDataStore? data,
    SettingsStore? settings,
    CloudSyncGateway? cloudSync,
    ReminderGateway? reminders,
    HapticsGateway? haptics,
    SoundGateway? sound,
    CalendarGateway? calendar,
    ClerkSessionGateway? clerk,
    ActiveSessionService? activeSession,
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
      googleIdToken: googleIdToken ?? const NoopGoogleIdTokenProvider(),
      secrets: secrets ?? InMemorySecretStore(),
      data: data ?? InMemoryAppDataStore(),
      settings: settings ?? InMemorySettingsStore(),
      cloudSync: cloudSync ?? const NoopCloudSyncGateway(),
      reminders: reminders ?? RecordingReminderGateway(),
      haptics: haptics ?? NoopHapticsGateway(),
      sound: sound ?? NoopSoundGateway(),
      calendar: calendar ?? FakeCalendarGateway(),
      clerk: clerk ?? const FakeClerkSessionGateway(),
      activeSession: activeSession,
    );
  }

  static AppDependencies? _current;

  static AppDependencies get current =>
      _current ??= AppDependencies.forCapabilities(PlatformCapabilities.current());

  /// The graph already built by the app or a test, or null when nothing asked
  /// for one yet. Lets a service read capabilities without constructing the
  /// whole composition root as a side effect of, say, playing a sound.
  static AppDependencies? get currentOrNull => _current;

  static set current(AppDependencies deps) => _current = deps;

  static void resetForTest() => _current = null;
}
