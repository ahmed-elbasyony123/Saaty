import 'package:flutter/material.dart';

import '../state/coordinators/timer_session_controller.dart';

/// Arabic display name for the device that currently owns the active session.
String remotePlatformArabicLabel(String? platform) => switch (platform) {
  'android' => 'الموبايل',
  'windows' || 'macos' || 'linux' => 'اللابتوب',
  'ios' => 'الآيفون',
  _ => 'جهازك الآخر',
};

/// Explicit confirmation dialog required before pulling a yielded or remote
/// session back to this device so it cannot happen by accident.
Future<bool> showTakeBackSessionConfirmDialog(
  BuildContext context, {
  String? remotePlatform,
}) async {
  final deviceName = remotePlatformArabicLabel(remotePlatform);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('استرجاع الجلسة هنا؟'),
        content: Text(
          'الجلسة مستمرة حالياً على $deviceName. '
          'استرجاعها هنا هيوقف العدّاد هناك ويكمّل الجلسة من نفس اللحظة على الجهاز ده.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('استرجاع هنا'),
          ),
        ],
      ),
    ),
  );
  return confirmed == true;
}

/// Shared cross-device Pomodoro status banner and action controls for Desktop
/// Home, Mobile Home, and Cinema View.
class CrossDeviceSessionBanner extends StatelessWidget {
  const CrossDeviceSessionBanner({
    super.key,
    required this.role,
    required this.canRequestHandoff,
    required this.isHandoffRequestedByMe,
    required this.canAcceptRemoteHandoff,
    required this.isRemoteLeaseStale,
    this.remoteOwnerPlatform,
    this.remainingClock,
    this.taskText,
    this.onRequestHandoff,
    this.onCancelHandoff,
    this.onAcceptHandoff,
    this.onTakeOverStale,
    this.onTakeBackYielded,
    this.remoteEndedPlatform,
    this.onDismissRemoteEnded,
    this.compact = false,
  });

  final CrossDeviceSessionRole role;
  final bool canRequestHandoff;
  final bool isHandoffRequestedByMe;
  final bool canAcceptRemoteHandoff;
  final bool isRemoteLeaseStale;
  final String? remoteOwnerPlatform;
  final String? remainingClock;
  final String? taskText;
  final VoidCallback? onRequestHandoff;
  final VoidCallback? onCancelHandoff;
  final VoidCallback? onAcceptHandoff;
  final VoidCallback? onTakeOverStale;
  final VoidCallback? onTakeBackYielded;

  /// Set when this device let go of a remote session that had already ended on
  /// a device that went away. Shown once, quietly, so the user knows nothing
  /// was recorded here rather than being left wondering.
  final String? remoteEndedPlatform;
  final VoidCallback? onDismissRemoteEnded;
  final bool compact;

  Future<void> _confirmAndTakeBack(BuildContext context) async {
    final confirmed = await showTakeBackSessionConfirmDialog(
      context,
      remotePlatform: remoteOwnerPlatform,
    );
    if (confirmed) {
      onTakeBackYielded?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final deviceName = remotePlatformArabicLabel(remoteOwnerPlatform);

    if (remoteEndedPlatform != null) {
      final endedDevice = remotePlatformArabicLabel(remoteEndedPlatform);
      return _statusCard(
        context,
        icon: Icons.devices_other_rounded,
        title: 'انتهت الجلسة على $endedDevice',
        subtitle: 'الجهاز التاني ساب الجلسة قبل ما تخلص، ومفيش دقايق اتسجلت هنا',
        accent: cs.outline,
        trailingAction: onDismissRemoteEnded == null
            ? null
            : IconButton(
                onPressed: onDismissRemoteEnded,
                icon: const Icon(Icons.close_rounded, size: 18),
                tooltip: 'إخفاء',
              ),
      );
    }

    if (role == CrossDeviceSessionRole.yielded) {
      return _statusCard(
        context,
        icon: Icons.swap_horiz_rounded,
        title: 'تم النقل إلى $deviceName',
        subtitle: remainingClock != null
            ? 'متبقي $remainingClock — الجلسة مستمرة على $deviceName'
            : 'الجلسة مستمرة حالياً على $deviceName',
        accent: cs.primary,
        trailingAction: OutlinedButton.icon(
          onPressed: onTakeBackYielded == null
              ? null
              : () => _confirmAndTakeBack(context),
          icon: const Icon(Icons.replay_rounded, size: 17),
          label: const Text('استرجاع الجلسة هنا'),
        ),
      );
    }

    if (role == CrossDeviceSessionRole.follower) {
      Widget? action;
      String subtitle;
      if (canAcceptRemoteHandoff) {
        subtitle = remainingClock != null
            ? 'متبقي $remainingClock — جاهزة للاستلام هنا'
            : 'تم طلب نقل الجلسة — اضغط للمتابعة هنا';
        action = FilledButton.icon(
          onPressed: onAcceptHandoff,
          icon: const Icon(Icons.play_arrow_rounded, size: 18),
          label: const Text('متابعة هنا'),
        );
      } else if (isRemoteLeaseStale) {
        subtitle = remainingClock != null
            ? 'متبقي $remainingClock — الجهاز الآخر غير متصل'
            : 'الجهاز الآخر غير متصل';
        action = OutlinedButton.icon(
          onPressed: onTakeOverStale,
          icon: const Icon(Icons.sync_lock_rounded, size: 17),
          label: const Text('استلام الجلسة هنا'),
        );
      } else {
        subtitle = remainingClock != null
            ? 'متبقي $remainingClock — عرض مباشر بدون تحكم'
            : 'عرض مباشر بدون تحكم';
      }

      return _statusCard(
        context,
        icon: Icons.devices_rounded,
        title: 'جلسة جارية على $deviceName',
        subtitle: subtitle,
        accent: cs.secondary,
        trailingAction: action,
      );
    }

    if (isHandoffRequestedByMe) {
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: cs.primaryContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.devices_rounded, size: 16, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'في انتظار جهاز آخر للاستلام…',
                style: TextStyle(
                  fontSize: compact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
            ),
            TextButton(
              onPressed: onCancelHandoff,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Text('إلغاء'),
            ),
          ],
        ),
      );
    }

    if (canRequestHandoff) {
      return OutlinedButton.icon(
        onPressed: onRequestHandoff,
        icon: const Icon(Icons.devices_rounded, size: 17),
        label: const Text('متابعة على جهاز آخر'),
        style: OutlinedButton.styleFrom(
          minimumSize: Size.fromHeight(compact ? 34 : 38),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _statusCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color accent,
    Widget? trailingAction,
  }) {
    final cs = Theme.of(context).colorScheme;
    final cleanTask = taskText?.trim();
    return Container(
      padding: EdgeInsets.all(compact ? 10 : 14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: compact ? 12.5 : 13.5,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: compact ? 11.5 : 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    if (cleanTask != null && cleanTask.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        cleanTask,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (trailingAction != null) ...[
            const SizedBox(height: 10),
            trailingAction,
          ],
        ],
      ),
    );
  }
}
