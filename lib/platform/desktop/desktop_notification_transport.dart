import '../../services/app_log.dart';
import '../../services/reminder_toast_plan.dart';
import '../desktop_shell.dart';
import '../notification_transport.dart';
import 'audioplayers_reminder_sound_player.dart';
import 'desktop_reminder_presenter.dart';
import 'flutter_windows_toast_presenter.dart';
import 'reminder_sound_player.dart';
import 'windows_toast_presenter.dart';

/// Binds the in-process `ReminderScheduler` to native Windows Toast
/// notifications.
///
/// The transport decides nothing about *when* a reminder is due (the scheduler
/// does) or *how* it should look (the [ReminderToastPlan] does). It owns
/// registration with the toast plugin and hands every reminder to
/// [DesktopReminderPresenter], which owns the toast-vs-fallback routing.
class DesktopNotificationTransport extends NotificationTransport {
  DesktopNotificationTransport({
    WindowsToastPresenter? presenter,
    ReminderSoundPlayer? soundPlayer,
    TrayService? tray,
    void Function(String title, String body)? onInAppBanner,
  }) {
    _toasts = presenter ?? FlutterLocalNotificationsToastPresenter();
    _presenter = DesktopReminderPresenter(
      toasts: _toasts,
      soundPlayer: soundPlayer ?? AudioplayersReminderSoundPlayer(),
      tray: tray,
      onInAppBanner: onInAppBanner,
    );
  }

  late final WindowsToastPresenter _toasts;
  late final DesktopReminderPresenter _presenter;

  void Function(CheckinTarget target)? _onOpenCheckin;
  void Function()? _onOpenRecap;
  Future<void> Function(CheckinTarget target, String replyText)? _onInlineReply;

  bool _initialized = false;

  bool get toastsBlocked => _presenter.toastsBlocked;

  @override
  bool get isSupported => true;

  /// Desktop reminders are driven by the app: nothing schedules them ahead of
  /// time, so the session has to keep a scheduler ticking while it is open.
  @override
  bool get requiresInProcessScheduler => true;

  @override
  Future<void> initialize({
    void Function(CheckinTarget target)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(CheckinTarget target, String replyText)? onInlineReply,
  }) async {
    _onOpenCheckin = onOpenCheckin;
    _onOpenRecap = onOpenRecap;
    _onInlineReply = onInlineReply;
    if (_initialized) return;
    final ready = await _toasts.initialize(
      onOpenCheckin: (target) => _onOpenCheckin?.call(target),
      onOpenRecap: () => _onOpenRecap?.call(),
      onInlineReply: (target, text) async {
        await _onInlineReply?.call(target, text);
      },
    );
    _initialized = ready;
    if (!ready) {
      _presenter.markToastsBlocked();
      logError(
        'windowsToastUnavailable',
        'Windows will not deliver toasts to this process; reminders fall back '
        'to the tray, the in-app banner and the chime.',
      );
    }
  }

  @override
  void attachFallback({
    TrayService? tray,
    void Function(String title, String body)? onBanner,
  }) {
    _presenter.attachFallback(tray: tray, onBanner: onBanner);
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
    String? soundKey,
    bool highPriority = false,
  }) =>
      _presenter.present(
        ReminderToastPlan.adHoc(
          id: id,
          title: title,
          body: body,
          payload: payload,
          soundKey: soundKey,
          highPriority: highPriority,
        ),
      );

  @override
  Future<void> showReminder(ReminderToastPlan plan) => _presenter.present(plan);

  @override
  Future<void> cancel(int id) async {
    // Windows can only retract a toast for an app with package identity; on an
    // unpackaged build this is a no-op and the toast expires on its own.
    try {
      await _toasts.cancel(id);
    } catch (e, st) {
      logError('windowsToastCancel', e, st);
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await _toasts.cancelAll();
    } catch (e, st) {
      logError('windowsToastCancelAll', e, st);
    }
  }
}
