import 'package:flutter/material.dart';

/// The dismissible banner the shell shows while the account holds rows this
/// device cannot open (#35).
///
/// It is deliberately a banner and not a dialog: the state is not an error the
/// user has to clear, it is a device that has not been given the passphrase
/// yet, and the app stays usable while it shows.
class E2eePassphraseBanner extends StatelessWidget {
  const E2eePassphraseBanner({
    super.key,
    required this.onEnterPassphrase,
    required this.onDismiss,
  });

  final VoidCallback onEnterPassphrase;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      elevation: 3,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.lock_outline_rounded, color: cs.primary),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'بياناتك في السحابة مشفّرة. أدخل كلمة مرور التشفير '
                      'عشان تقدر تقراها على الجهاز ده.',
                      style: TextStyle(fontSize: 13, height: 1.45),
                    ),
                  ),
                  IconButton(
                    tooltip: 'إخفاء',
                    visualDensity: VisualDensity.compact,
                    onPressed: onDismiss,
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 34, bottom: 4),
                  child: FilledButton.tonal(
                    onPressed: onEnterPassphrase,
                    child: const Text('إدخال كلمة المرور'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
