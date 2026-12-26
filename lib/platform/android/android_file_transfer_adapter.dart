import 'dart:io';
import 'package:share_plus/share_plus.dart';
import '../file_transfer_adapter.dart';

/// Android file transfer implementation backed by `share_plus`.
class AndroidFileTransferAdapter extends FileTransferAdapter {
  @override
  Future<String?> saveTextFile({
    required String suggestedName,
    required String content,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async {
    try {
      final safeName = sanitizeFileName(suggestedName);
      final dir = Directory.systemTemp.createTempSync('saaty_export');
      final file = File('${dir.path}/$safeName');
      file.writeAsStringSync(content);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: mimeType)],
        subject: safeName,
      );
      return file.path;
    } catch (_) {
      await Share.share(content, subject: sanitizeFileName(suggestedName));
      return null;
    }
  }

  @override
  Future<String?> pickTextFile({
    List<String> allowedExtensions = const [],
  }) async =>
      null;

  @override
  Future<bool> shareText(String text, {String? subject}) async {
    try {
      await Share.share(text, subject: subject);
      return true;
    } catch (_) {
      return false;
    }
  }
}
