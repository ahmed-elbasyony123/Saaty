/// Seam 4: Cross-platform text file save, pick, and share boundary (3 methods).
abstract class FileTransferAdapter {
  /// Saves [content] to a file. On mobile this invokes the OS share sheet for
  /// a generated temp file; on desktop it opens a native Save File dialog (#37).
  /// Returns the saved path when known, or null if cancelled/unavailable.
  Future<String?> saveTextFile({
    required String suggestedName,
    required String content,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  });

  /// Opens a native file picker and returns the selected file's text contents,
  /// or null if cancelled/unavailable.
  Future<String?> pickTextFile({
    List<String> allowedExtensions = const [],
  });

  /// Shares [text] via the OS share sheet (mobile) or clipboard copy (desktop).
  Future<bool> shareText(
    String text, {
    String? subject,
  });
}

class NoopFileTransferAdapter extends FileTransferAdapter {
  @override
  Future<String?> saveTextFile({
    required String suggestedName,
    required String content,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async =>
      null;

  @override
  Future<String?> pickTextFile({
    List<String> allowedExtensions = const [],
  }) async =>
      null;

  @override
  Future<bool> shareText(String text, {String? subject}) async => false;
}

/// Makes [name] safe for filesystem paths and OS Save/Share dialogs: no
/// directory separators, none of `\ / : * ? " < > |`, no control chars, no
/// trailing dot or space, and never empty.
String sanitizeFileName(String name) {
  var cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
  cleaned = cleaned.replaceFirst(RegExp(r'[. ]+$'), '');
  if (cleaned.isEmpty) return 'saaty-export';
  return cleaned;
}
