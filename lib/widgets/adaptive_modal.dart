import 'package:flutter/material.dart';

import '../platform/platform_capabilities.dart';

/// Shows [builder] as a bottom sheet on mobile and as a centered dialog on
/// desktop, so screens never branch on platform themselves.
///
/// Pass [capabilities] to pin the platform; it defaults to the current one.
Future<T?> showAdaptiveModal<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  PlatformCapabilities? capabilities,
  bool isScrollControlled = true,
  bool useSafeArea = true,
  bool barrierDismissible = true,
  double desktopMaxWidth = 460,
}) {
  final caps = capabilities ?? PlatformCapabilities.current();

  if (caps.isMobile) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      isDismissible: barrierDismissible,
      enableDrag: barrierDismissible,
      builder: builder,
    );
  }

  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (dialogContext) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: desktopMaxWidth),
        child: builder(dialogContext),
      ),
    ),
  );
}
