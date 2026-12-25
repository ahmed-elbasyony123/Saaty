import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/app_dependencies.dart';
import '../platform/platform_capabilities.dart';

/// The desktop width each converted sheet opens at (#32).
///
/// The numbers live here so a call site cannot drift from the spec, and so a
/// test can assert the same constants the sheets actually use.
abstract final class SaatyDialogWidth {
  static const double checkin = 540;
  static const double goalPicker = 480;
  static const double manualPomodoro = 540;
  static const double showcase = 480;
  static const double moodGallery = 680;
}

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
  double desktopMaxHeightFactor = 0.85,
}) {
  final caps =
      capabilities ??
      AppDependencies.currentOrNull?.capabilities ??
      PlatformCapabilities.current();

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

  final window = MediaQuery.sizeOf(context);

  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (dialogContext) {
      final content = Dialog(
        clipBehavior: Clip.antiAlias,
        // The vertical inset is what makes the height cap real: the dialog's
        // own 24 px padding would otherwise be taken out of the height first.
        insetPadding: EdgeInsets.symmetric(
          horizontal: 24,
          vertical: window.height * (1 - desktopMaxHeightFactor) / 2,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: desktopMaxWidth,
            maxHeight: window.height * desktopMaxHeightFactor,
          ),
          child: builder(dialogContext),
        ),
      );
      // Esc closes it, as it closes every other dialog on the platform. It
      // stays bound even when the barrier is guarded: a click outside is an
      // accident, Esc is a decision (#40).
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (Navigator.of(dialogContext).canPop()) {
              Navigator.of(dialogContext).pop();
            }
          },
        },
        child: Focus(autofocus: true, child: content),
      );
    },
  );
}
