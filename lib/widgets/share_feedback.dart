import 'package:flutter/material.dart';

import '../platform/platform.dart';

/// Shares [text] through the platform seam and confirms the result.
///
/// On desktop the seam copies to the clipboard, so the snackbar is the only
/// feedback the user gets; on mobile the OS share sheet is its own
/// confirmation and nothing is shown here (#37).
Future<bool> shareTextWithFeedback(
  BuildContext context,
  String text, {
  String? subject,
  String copiedMessage = 'تم النسخ إلى الحافظة ✓',
}) async {
  final deps = AppDependencies.current;
  final ok = await deps.files.shareText(text, subject: subject);
  if (!context.mounted) return ok;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return ok;
  if (!ok) {
    messenger.showSnackBar(
      const SnackBar(content: Text('تعذر نسخ النص — جرّب تاني.')),
    );
    return false;
  }
  if (deps.capabilities.isDesktop) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(copiedMessage),
        duration: const Duration(seconds: 2),
      ),
    );
  }
  return true;
}
