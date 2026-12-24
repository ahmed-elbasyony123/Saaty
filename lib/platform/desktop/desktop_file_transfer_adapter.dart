import 'dart:io';

import 'package:flutter/services.dart';

import '../file_transfer_adapter.dart';
import 'desktop_file_dialogs.dart';

/// Writes [text] to the OS clipboard. Injected so a test can prove the
/// fallback when the clipboard channel is unavailable.
typedef ClipboardWriter = Future<void> Function(String text);

/// Desktop file transfer: native Save/Open dialogs for files, the clipboard
/// for text (#37).
///
/// Every method answers "did the user end up with something?" with null or
/// false rather than throwing: the plugin channel is absent on a platform the
/// app does not ship for, a chosen folder can be read-only, and a picked file
/// can be binary. Callers show their own message; this class never talks to
/// the UI.
class DesktopFileTransferAdapter extends FileTransferAdapter {
  DesktopFileTransferAdapter({
    DesktopFileDialogs? dialogs,
    ClipboardWriter? clipboardWriter,
  })  : _dialogs = dialogs ?? const FileSelectorDialogs(),
        _clipboardWriter = clipboardWriter ?? _writeClipboard;

  final DesktopFileDialogs _dialogs;
  final ClipboardWriter _clipboardWriter;

  /// Refuses to read a picked file larger than this into memory. A backup or a
  /// day of journal text is kilobytes; anything near this is the wrong file.
  static const int maxReadBytes = 32 * 1024 * 1024;

  static Future<void> _writeClipboard(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<String?> saveTextFile({
    required String suggestedName,
    required String content,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async {
    try {
      final chosen = await _dialogs.chooseSavePath(
        suggestedName: sanitizeFileName(suggestedName),
        mimeType: mimeType,
        allowedExtensions: allowedExtensions,
      );
      if (chosen == null) return null;
      final path = ensureExtension(chosen, allowedExtensions);
      await File(path).writeAsString(content, flush: true);
      return path;
    } catch (_) {
      // Cancelled by the OS, no plugin on this platform, or the target folder
      // rejected the write. Either way the caller has no saved path.
      return null;
    }
  }

  @override
  Future<String?> pickTextFile({
    List<String> allowedExtensions = const [],
  }) async {
    try {
      final path = await _dialogs.chooseOpenPath(
        allowedExtensions: allowedExtensions,
      );
      if (path == null) return null;
      final file = File(path);
      if (await file.length() > maxReadBytes) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> shareText(String text, {String? subject}) async {
    try {
      await _clipboardWriter(text);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Makes [name] safe to hand to a Windows Save dialog: no directory
/// separators, none of `\ / : * ? " < > |`, no trailing dot or space, and
/// never empty.
String sanitizeFileName(String name) {
  var cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
  cleaned = cleaned.replaceFirst(RegExp(r'[. ]+$'), '');
  if (cleaned.isEmpty) return 'saaty-export';
  return cleaned;
}

/// Adds the expected extension to [path] when the user typed a bare name.
///
/// A path that already carries some extension is left alone: if the user
/// deliberately typed `notes.txt` while the filter said `.md`, overriding the
/// name they can see in the dialog would be worse than the mismatch.
String ensureExtension(String path, List<String> allowedExtensions) {
  if (allowedExtensions.isEmpty) return path;
  final fileName = path.split(RegExp(r'[\\/]')).last;
  final dot = fileName.lastIndexOf('.');
  if (dot > 0 && dot < fileName.length - 1) return path;
  final extension = allowedExtensions.first
      .trim()
      .replaceFirst(RegExp(r'^\.+'), '')
      .toLowerCase();
  if (extension.isEmpty) return path;
  return '$path.$extension';
}
