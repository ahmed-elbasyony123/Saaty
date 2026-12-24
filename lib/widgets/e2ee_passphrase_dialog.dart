import 'package:flutter/material.dart';

import '../services/e2ee_passphrase_policy.dart';

/// Collects an E2EE passphrase (#35).
///
/// The dialog owns no rule of its own: the coordinator decides whether a
/// candidate is acceptable, and returns [E2eePassphraseOutcome].
class E2eePassphraseDialog extends StatefulWidget {
  const E2eePassphraseDialog({
    super.key,
    required this.changeExisting,
    required this.onSubmit,
  });

  /// True when a passphrase is already set on this device.
  final bool changeExisting;

  /// Runs the setup or the change.
  final Future<E2eePassphraseOutcome> Function({
    required String current,
    required String next,
  }) onSubmit;

  /// Shows the dialog. Returns true when a passphrase was stored.
  static Future<bool> show(
    BuildContext context, {
    required bool changeExisting,
    required Future<E2eePassphraseOutcome> Function({
      required String current,
      required String next,
    }) onSubmit,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => E2eePassphraseDialog(
        changeExisting: changeExisting,
        onSubmit: onSubmit,
      ),
    );
    return result ?? false;
  }

  @override
  State<E2eePassphraseDialog> createState() => _E2eePassphraseDialogState();
}

class _E2eePassphraseDialogState extends State<E2eePassphraseDialog> {
  final TextEditingController _current = TextEditingController();
  final TextEditingController _next = TextEditingController();
  bool _busy = false;
  String _error = '';

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final outcome = await widget.onSubmit(
      current: _current.text,
      next: _next.text,
    );
    if (!mounted) return;
    if (outcome.applied) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = outcome.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final change = widget.changeExisting;
    return AlertDialog(
      title: Text(change ? 'تغيير كلمة مرور التشفير' : 'كلمة مرور التشفير'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              change
                  ? 'التغيير مبيعملش إعادة تشفير للسجلات القديمة: اللي اتشفّر '
                      'بكلمة المرور القديمة هيفضل بيها.'
                  : 'كلمة المرور دي بتشفّر يومياتك وجلسات التركيز قبل ما تروح '
                      'السحابة. احفظها في مكان آمن — مفيش استرجاع لو ضاعت.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (change) ...[
              TextField(
                controller: _current,
                obscureText: true,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'كلمة المرور الحالية',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _next,
              obscureText: true,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: change ? 'كلمة المرور الجديدة' : 'كلمة مرور التشفير',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                _error,
                style: TextStyle(fontSize: 12, color: cs.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(change ? 'تغيير' : 'تفعيل التشفير'),
        ),
      ],
    );
  }
}
