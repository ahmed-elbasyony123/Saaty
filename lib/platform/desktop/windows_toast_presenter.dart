import '../../services/reminder_toast_plan.dart';

/// The toast seam: everything that touches the Windows notification plugin.
///
/// All decisions (title, body, alarm vs notification, silent vs OS sound, ring
/// count, inline reply) are already made in [ReminderToastPlan] before a plan
/// reaches this seam, so they stay unit-testable off Windows.
abstract class WindowsToastPresenter {
  /// Registers the plugin. Returns false when Windows will not deliver toasts
  /// to this process at all (portable zip, notifications switched off).
  Future<bool> initialize({
    required void Function(CheckinTarget target) onOpenCheckin,
    required void Function() onOpenRecap,
    required Future<void> Function(CheckinTarget target, String replyText)
    onInlineReply,
  });

  /// Shows one toast. Returns false when toasts are known to be unavailable.
  Future<bool> present(ReminderToastPlan plan);

  Future<void> cancel(int id);

  Future<void> cancelAll();
}
