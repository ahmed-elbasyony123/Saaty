import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../services/backup_service.dart';
import '../../services/haptic_service.dart';

/// Shared post-restore flow for both file and JSON-paste restore dialogs.
Future<void> applyBackupRestoreOutcome(
  ({bool ok, String message, AppSettings? settings}) res, {
  required BuildContext parentContext,
  required Future<void> Function(AppSettings) onSettingsChanged,
  Future<void> Function()? onBackupRestored,
  VoidCallback? closeDialog,
}) async {
  if (res.settings != null) {
    await onSettingsChanged(res.settings!);
  }
  if (res.ok) {
    await onBackupRestored?.call();
  }
  closeDialog?.call();
  if (parentContext.mounted) {
    ScaffoldMessenger.of(parentContext).showSnackBar(
      SnackBar(content: Text(res.message)),
    );
  }
}

/// Desktop backup row: Save File and Open File through the native dialogs
/// (#37).
///
/// Clipboard copy and paste-JSON stay in the backup section above this row;
/// this widget only adds the file route, so the mobile layout is untouched.
class BackupFileActions extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final Future<void> Function()? onBackupRestored;

  const BackupFileActions({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.onBackupRestored,
  });

  @override
  State<BackupFileActions> createState() => _BackupFileActionsState();
}

class _BackupFileActionsState extends State<BackupFileActions> {
  bool _busy = false;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveToFile() async {
    if (_busy) return;
    HapticService.tap();
    setState(() => _busy = true);
    try {
      final res = await BackupService.saveBackupToFile(widget.settings);
      _snack(res.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreFromFile() async {
    if (_busy) return;
    HapticService.tap();
    setState(() => _busy = true);
    try {
      final res = await BackupService.restoreFromFile();
      await applyBackupRestoreOutcome(
        res,
        parentContext: context,
        onSettingsChanged: widget.onSettingsChanged,
        onBackupRestored: widget.onBackupRestored,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _saveToFile,
            icon: const Icon(Icons.save_alt_rounded, size: 18),
            label: const Text('حفظ في ملف'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _restoreFromFile,
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: const Text('استرجاع من ملف'),
          ),
        ),
      ],
    );
  }
}
