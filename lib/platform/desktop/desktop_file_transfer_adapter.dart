import 'package:flutter/services.dart';
import '../file_transfer_adapter.dart';

/// Desktop file transfer implementation.
///
/// Shares text directly via the system clipboard. Native Save/Open file dialogs
/// are wired in #37.
class DesktopFileTransferAdapter extends FileTransferAdapter {
  @override
  Future<String?> saveTextFile({
    required String suggestedName,
    required String content,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async {
    // Native Save File dialog is implemented in #37; fall back cleanly.
    return null;
  }

  @override
  Future<String?> pickTextFile({
    List<String> allowedExtensions = const [],
  }) async =>
      null;

  @override
  Future<bool> shareText(String text, {String? subject}) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      return true;
    } catch (_) {
      return false;
    }
  }
}
