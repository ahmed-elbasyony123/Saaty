/// Seam 2: OS-neutral notification transport boundary.
///
/// Android maps to `flutter_local_notifications` channels/alarms; desktop maps
/// to native Windows Toast notifications (implemented in #30).
abstract class NotificationTransport {
  bool get isSupported;

  Future<void> initialize({
    void Function(int hour)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(int hour, String replyText)? onInlineReply,
  });

  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
    String? soundKey,
    bool highPriority = false,
  });

  Future<void> cancel(int id);

  Future<void> cancelAll();
}

class NoopNotificationTransport extends NotificationTransport {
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
