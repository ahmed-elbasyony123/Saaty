import 'package:file_selector/file_selector.dart';

/// Seam: the two native file dialogs desktop text transfer needs (#37).
///
/// Only paths cross this boundary. Reading and writing the file stays in
/// [DesktopFileTransferAdapter], so a unit test can hand the adapter a fake
/// dialog and a real temp directory instead of a plugin channel.
abstract class DesktopFileDialogs {
  /// Opens the OS Save File dialog and returns the chosen path, or null when
  /// the user cancels.
  Future<String?> chooseSavePath({
    required String suggestedName,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  });

  /// Opens the OS Open File dialog and returns the chosen path, or null when
  /// the user cancels.
  Future<String?> chooseOpenPath({
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  });
}

/// [DesktopFileDialogs] backed by `file_selector`, the Flutter-team plugin
/// whose Windows implementation calls the common-item dialogs.
class FileSelectorDialogs implements DesktopFileDialogs {
  const FileSelectorDialogs();

  @override
  Future<String?> chooseSavePath({
    required String suggestedName,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async {
    final location = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: buildTypeGroups(
        mimeType: mimeType,
        allowedExtensions: allowedExtensions,
      ),
    );
    return location?.path;
  }

  @override
  Future<String?> chooseOpenPath({
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async {
    final file = await openFile(
      acceptedTypeGroups: buildTypeGroups(
        mimeType: mimeType,
        allowedExtensions: allowedExtensions,
      ),
    );
    return file?.path;
  }
}

/// Builds the dialog filter for [allowedExtensions], falling back to the
/// conventional extensions of [mimeType].
///
/// Windows rejects a type group that sets a label but no extensions, so the
/// list is either non-empty or omitted entirely (no filter, every file shown).
List<XTypeGroup> buildTypeGroups({
  required String mimeType,
  required List<String> allowedExtensions,
}) {
  final extensions = <String>[];
  for (final raw in allowedExtensions) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^\.+'), '').toLowerCase();
    if (cleaned.isNotEmpty && !extensions.contains(cleaned)) {
      extensions.add(cleaned);
    }
  }
  if (extensions.isEmpty) {
    extensions.addAll(extensionsForMimeType(mimeType));
  }
  if (extensions.isEmpty) return const [];
  return [
    XTypeGroup(
      label: extensions.map((e) => '.$e').join(', '),
      extensions: extensions,
    ),
  ];
}

/// The extensions a mime type is normally saved with.
List<String> extensionsForMimeType(String mimeType) {
  switch (mimeType.toLowerCase().trim()) {
    case 'application/json':
    case 'text/json':
      return const ['json'];
    case 'text/markdown':
    case 'text/x-markdown':
      return const ['md'];
    case 'text/plain':
      return const ['txt'];
    default:
      return const [];
  }
}
