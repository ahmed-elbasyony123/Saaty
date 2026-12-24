import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Writes each versioned procedural SFX WAV once under
/// `<appSupport>/sfx_cache/<key>.wav` and hands back the file path.
///
/// Windows Media Foundation plays `DeviceFileSource` reliably where in-memory
/// `BytesSource` failed (#28), so the desktop build reuses a written file
/// instead of re-synthesising on every tap. Writes go through a temporary file
/// and a rename, so a half-written WAV is never handed to the player, and
/// concurrent requests for the same key share one write.
class SfxCache {
  SfxCache({
    required Future<Directory> Function() resolveDirectory,
    this.folderName = defaultFolderName,
  }) : _resolveDirectory = resolveDirectory;

  /// Folder inside the application-support directory that holds the WAVs.
  static const String defaultFolderName = 'sfx_cache';

  final Future<Directory> Function() _resolveDirectory;
  final String folderName;

  final Map<String, String> _paths = <String, String>{};
  final Map<String, Future<String>> _inFlight = <String, Future<String>>{};
  Directory? _directory;

  /// Folder holding the cached WAVs, created on first use.
  Future<Directory> directory() async {
    final existing = _directory;
    if (existing != null) return existing;
    final parent = await _resolveDirectory();
    final target = Directory(p.join(parent.path, folderName));
    await target.create(recursive: true);
    _directory = target;
    return target;
  }

  /// Returns the path of `<key>.wav`, calling [build] only when the file is
  /// missing or empty. A cached file survives app restarts, so the second
  /// launch plays without synthesising anything.
  Future<String> ensureFile(String key, Uint8List Function() build) {
    final pending = _inFlight[key];
    if (pending != null) return pending;
    final future = _ensureFile(key, build).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future;
  }

  Future<String> _ensureFile(String key, Uint8List Function() build) async {
    final cachedPath = _paths[key];
    if (cachedPath != null && await _isUsable(File(cachedPath))) {
      return cachedPath;
    }

    final folder = await directory();
    final file = File(p.join(folder.path, '${_safeKey(key)}.wav'));
    if (!await _isUsable(file)) {
      final temp = File('${file.path}.tmp');
      await temp.writeAsBytes(build(), flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await temp.rename(file.path);
    }
    _paths[key] = file.path;
    return file.path;
  }

  /// A cached WAV is usable when it exists and is not empty; a truncated file
  /// from a crashed write is rebuilt on the next play.
  static Future<bool> _isUsable(File file) async {
    try {
      if (!await file.exists()) return false;
      return await file.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Keys are app-defined (`tap_v2`, `cs_streak_flame_v2`), but a future key
  /// must never be able to walk out of the cache folder.
  static String _safeKey(String key) =>
      key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
}
