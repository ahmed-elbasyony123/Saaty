import '../services/reminder_toast_plan.dart';
import 'desktop_shell.dart';

/// Seam 2: OS-neutral notification transport boundary.
///
/// Android maps to `flutter_local_notifications` channels/alarms; desktop maps
/// to native Windows Toast notifications (implemented in #30).
abstract class NotificationTransport {
  bool get isSupported;

  /// Whether the app has to drive reminders itself on this platform.
  ///
  /// Android hands the whole schedule to the OS, so it stays `false`; desktop
  /// has no scheduler to hand it to, so it keeps a `ReminderScheduler` ticking
  /// in-process while Saaty is open and shows the toasts itself.
  bool get requiresInProcessScheduler => false;

  Future<void> initialize({
    void Function(CheckinTarget target)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(CheckinTarget target, String replyText)? onInlineReply,
  });

  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
    String? soundKey,
    bool highPriority = false,
  });

  /// Shows a reminder the `ReminderScheduler` decided is due.
  ///
  /// The default keeps Android's existing channel and alarm mapping by
  /// forwarding to [show]; the desktop transport overrides it to honour the
  /// plan's scenario, sound route and inline quick reply.
  Future<void> showReminder(ReminderToastPlan plan) => show(
        id: plan.id,
        title: plan.title,
        body: plan.body,
        payload: plan.payload,
        soundKey: plan.soundKey,
        highPriority: plan.highPriority,
      );

  /// Gives the transport the tray and the in-app banner it needs when the OS
  /// refuses to show a notification at all. Only desktop uses it.
  void attachFallback({
    TrayService? tray,
    void Function(String title, String body)? onBanner,
  }) {}

  Future<void> cancel(int id);

  Future<void> cancelAll();
}

class NoopNotificationTransport extends NotificationTransport {
  @override
  bool get isSupported => false;

  @override
  Future<void> initialize({
    void Function(CheckinTarget target)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(CheckinTarget target, String replyText)? onInlineReply,
  }) async {}

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
    String? soundKey,
    bool highPriority = false,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}
