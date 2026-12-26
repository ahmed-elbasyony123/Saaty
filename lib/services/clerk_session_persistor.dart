import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:path/path.dart' as p;

import '../platform/clerk_session_directory.dart';
import 'app_log.dart';

/// Clerk's session cache, written where the platform can actually keep it.
///
/// This is Clerk's [clerk.DefaultPersistor] with the two things that lost the
/// session on Android fixed:
///
/// - the folder is created before the first write (`create(recursive: true)`),
///   so a missing directory is not a silent failure;
/// - a failed write is caught, recorded in [lastWriteFailed] and handed to
///   [onWriteFailed] instead of throwing inside a timer where nothing can see
///   it. A session that cannot be saved now says so.
///
/// The on-disk shape is Clerk's own: one JSON object of key/value pairs in
/// [ClerkSessionDirectory.fileName], written on a short debounce.
class SaatyClerkPersistor implements clerk.Persistor {
  SaatyClerkPersistor({
    Future<Directory> Function()? resolveDirectory,
    this.onWriteFailed,
    this.writeDelay = const Duration(milliseconds: 600),
  }) : _resolveDirectory = resolveDirectory ?? ClerkSessionDirectory.resolve;

  /// Called when a write fails, so the failure reaches the log and the UI
  /// instead of disappearing.
  final void Function(Object error, StackTrace stack)? onWriteFailed;

  /// Debounce before the cache is written, matching Clerk's own persistor.
  final Duration writeDelay;

  final Future<Directory> Function() _resolveDirectory;
  final Map<String, dynamic> _cache = <String, dynamic>{};

  File? _file;
  Timer? _timer;
  bool _lastWriteFailed = false;

  /// True when the most recent write did not reach the disk.
  bool get lastWriteFailed => _lastWriteFailed;

  /// The file the cache is written to, once [initialize] has run.
  File? get file => _file;

  @override
  Future<void> initialize() async {
    if (_file != null) return;
    final directory = await _resolveDirectory();
    _file = File(p.join(directory.path, ClerkSessionDirectory.fileName));
    try {
      await directory.create(recursive: true);
    } catch (error, stack) {
      _report(error, stack);
    }
    try {
      final file = _file!;
      if (await file.exists()) {
        final data = await file.readAsString();
        final decoded = json.decode(data);
        if (decoded is Map<String, dynamic>) {
          _cache.addAll(decoded);
        }
      }
    } on FormatException catch (_) {
      // A corrupt cache is not worth keeping: drop it and start clean.
      try {
        await _file!.delete();
      } catch (_) {}
    } catch (error, stack) {
      _report(error, stack);
    }
  }

  @override
  void terminate() {
    if (_timer != null) {
      unawaited(flush());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  FutureOr<T?> read<T>(String key) => _cache[key] as T?;

  @override
  FutureOr<void> write<T>(String key, T value) {
    _cache[key] = value;
    _scheduleSave();
  }

  @override
  FutureOr<void> delete(String key) {
    if (_cache.containsKey(key)) {
      _cache.remove(key);
      _scheduleSave();
    }
  }

  /// Writes now instead of on the debounce. Awaitable, so a caller that is
  /// about to lose the process (or a test) can be sure the bytes landed.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    final file = _file;
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(json.encode(_cache));
      _lastWriteFailed = false;
    } catch (error, stack) {
      _lastWriteFailed = true;
      _report(error, stack);
    }
  }

  /// Drops the in-memory cache, cancels any pending debounced write, and
  /// deletes the persisted session file (`clerk_sdk.json`) from disk.
  Future<void> clear() async {
    _timer?.cancel();
    _timer = null;
    _cache.clear();
    final target = _file ??
        File(p.join((await _resolveDirectory()).path, ClerkSessionDirectory.fileName));
    try {
      if (await target.exists()) {
        await target.delete();
      }
      _lastWriteFailed = false;
    } catch (error, stack) {
      _lastWriteFailed = true;
      _report(error, stack);
    }
  }

  void _scheduleSave() {
    _timer?.cancel();
    _timer = Timer(writeDelay, () {
      unawaited(flush());
    });
  }

  void _report(Object error, StackTrace stack) {
    logError('clerkSessionPersist', error, stack);
    onWriteFailed?.call(error, stack);
  }
}
