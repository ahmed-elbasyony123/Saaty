import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_local_notifications_windows/flutter_local_notifications_windows.dart';

import '../../services/app_log.dart';
import '../../services/reminder_toast_plan.dart';
import 'windows_toast_presenter.dart';

/// Locked Windows identity of the app.
///
/// The Start Menu shortcut has to be stamped with the same AppUserModelID and
/// ToastActivatorCLSID, otherwise Windows shows the toast but activation lands
/// nowhere. The installer work reads these values from here so the two sides
/// cannot drift apart.
const String kSaatyWindowsAppName = 'ساعتي';
const String kSaatyWindowsAppUserModelId = 'com.saaty.app.desktop';
const String kSaatyWindowsToastActivatorClsid =
    'c1f0a5c8-4d2e-4f7a-9b3d-6e8a1c2b5d40';

/// Thin adapter over `flutter_local_notifications` + its Windows
/// implementation.
class FlutterLocalNotificationsToastPresenter implements WindowsToastPresenter {
  FlutterLocalNotificationsToastPresenter({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  void Function(int hour)? _onOpenCheckin;
  void Function()? _onOpenRecap;
  Future<void> Function(int hour, String replyText)? _onInlineReply;

  @override
  Future<bool> initialize({
    required void Function(int hour) onOpenCheckin,
    required void Function() onOpenRecap,
    required Future<void> Function(int hour, String replyText) onInlineReply,
  }) async {
    _onOpenCheckin = onOpenCheckin;
    _onOpenRecap = onOpenRecap;
    _onInlineReply = onInlineReply;
    try {
      final initialized = await _plugin.initialize(
        const InitializationSettings(
          windows: WindowsInitializationSettings(
            appName: kSaatyWindowsAppName,
            appUserModelId: kSaatyWindowsAppUserModelId,
            guid: kSaatyWindowsToastActivatorClsid,
          ),
        ),
        onDidReceiveNotificationResponse: _handleResponse,
      );
      return initialized ?? false;
    } catch (e, st) {
      logError('windowsToastInit', e, st);
      return false;
    }
  }

  @override
  Future<bool> present(ReminderToastPlan plan) async {
    try {
      await _plugin.show(
        plan.id,
        plan.title,
        plan.body,
        NotificationDetails(windows: _details(plan)),
        payload: plan.payload,
      );
      return true;
    } on MissingPluginException catch (e, st) {
      logError('windowsToastMissing', e, st);
      return false;
    } on UnsupportedError catch (e, st) {
      logError('windowsToastUnsupported', e, st);
      return false;
    } catch (e, st) {
      // Anything else is treated as transient: the transport logs it, falls
      // back for this reminder, and keeps trying on the next one.
      logError('windowsToastShow', e, st);
      rethrow;
    }
  }

  @override
  Future<void> cancel(int id) async {
    // Windows can only retract a toast for an app with package identity; on an
    // unpackaged build this is a no-op and the toast expires on its own.
    try {
      await _plugin.cancel(id);
    } catch (e, st) {
      logError('windowsToastCancel', e, st);
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } catch (e, st) {
      logError('windowsToastCancelAll', e, st);
    }
  }

  Future<void> _handleResponse(NotificationResponse response) async {
    final payload = response.payload;
    if (payload == kDailyRecapPayload) {
      _onOpenRecap?.call();
      return;
    }
    if (payload == kPomodoroDonePayload) return;
    final hour = tryParseCheckinHour(payload) ?? _previousHour();
    final input = response.input?.trim() ?? '';
    final onInlineReply = _onInlineReply;
    if (input.isNotEmpty && onInlineReply != null) {
      await onInlineReply(hour, input);
      return;
    }
    _onOpenCheckin?.call(hour);
  }

  int _previousHour() {
    final hour = DateTime.now().hour;
    return hour == 0 ? 23 : hour - 1;
  }

  WindowsNotificationDetails _details(ReminderToastPlan plan) {
    final alarm = plan.scenario == ReminderToastScenario.alarm;
    return WindowsNotificationDetails(
      actions: [
        if (plan.hasQuickReply)
          WindowsAction(
            content: plan.quickReplyButtonLabel,
            arguments: plan.payload,
            inputId: plan.quickReplyInputId,
            activationType: WindowsActivationType.foreground,
            activationBehavior: WindowsNotificationBehavior.dismiss,
          ),
      ],
      inputs: [
        if (plan.hasQuickReply)
          WindowsTextInput(
            id: plan.quickReplyInputId,
            title: plan.quickReplyButtonLabel,
            placeHolderContent: plan.quickReplyPlaceholder,
          ),
      ],
      scenario: alarm ? WindowsNotificationScenario.alarm : null,
      duration: alarm ? WindowsNotificationDuration.long : null,
      audio: _audio(plan, alarm),
    );
  }

  WindowsNotificationAudio? _audio(ReminderToastPlan plan, bool alarm) {
    if (plan.silent) return WindowsNotificationAudio.silent();
    if (alarm) {
      return WindowsNotificationAudio.preset(
        sound: WindowsNotificationSound.alarm2,
        shouldLoop: true,
      );
    }
    return null;
  }
}
