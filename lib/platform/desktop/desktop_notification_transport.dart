import '../notification_transport.dart';

/// Desktop notification transport stub (Windows Toast + inline quick-reply
/// implemented in #30).
class DesktopNotificationTransport extends NotificationTransport {
  @override
  bool get isSupported => false;

  @override
  Future<void> initialize({
    void Function(int hour)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(int hour, String replyText)? onInlineReply,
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
