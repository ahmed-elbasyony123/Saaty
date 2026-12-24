import '../platform/file_transfer_adapter.dart';

/// Outcome of writing a backup through the platform file transfer seam.
///
/// [cancelled] is kept apart from a failure so the UI can say "nothing was
/// saved because you closed the dialog" instead of implying an error.
typedef BackupFileSave = ({
  bool ok,
  bool cancelled,
  String? path,
  String message,
});

/// Backup JSON in and out of a file, through [FileTransferAdapter] (#37).
///
/// The service itself is pure: it owns the file name and the wording, and the
/// adapter owns the dialog and the disk. That split is what lets a unit test
/// assert the contract without a plugin channel.
class BackupTransferService {
  const BackupTransferService(this.files);

  final FileTransferAdapter files;

  /// `saaty-backup-2026-12-24.json` — sorts chronologically in a folder of
  /// daily backups.
  static String suggestedFileName(DateTime at) {
    final year = at.year.toString().padLeft(4, '0');
    final month = at.month.toString().padLeft(2, '0');
    final day = at.day.toString().padLeft(2, '0');
    return 'saaty-backup-$year-$month-$day.json';
  }

  Future<BackupFileSave> saveJson(String jsonStr, {DateTime? now}) async {
    final name = suggestedFileName(now ?? DateTime.now());
    final path = await files.saveTextFile(
      suggestedName: name,
      content: jsonStr,
      mimeType: 'application/json',
      allowedExtensions: const ['json'],
    );
    if (path == null) {
      return (
        ok: false,
        cancelled: true,
        path: null,
        message: 'اتلغى الحفظ — مفيش ملف اتكتب.',
      );
    }
    return (
      ok: true,
      cancelled: false,
      path: path,
      message: 'تم حفظ النسخة الاحتياطية في:\n$path',
    );
  }

  /// Returns the picked file's text, or null when nothing was picked or the
  /// file could not be read.
  Future<String?> pickJson() =>
      files.pickTextFile(allowedExtensions: const ['json']);
}
