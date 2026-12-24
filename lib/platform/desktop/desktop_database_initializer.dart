import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Desktop SQLite bootstrap for `sqflite`.
///
/// The Android build keeps using the `sqflite` plugin. On desktop the very same
/// `DatabaseService` code path (`getDatabasesPath()` + `openDatabase()`) is
/// served by `sqflite_common_ffi`, so every FFI detail lives in this file and
/// nothing outside `lib/platform/` has to import `sqflite_common_ffi`.
///
/// The database is `saaty_v2.db` inside `%APPDATA%\Saaty\Saaty\`. Roaming
/// AppData is resolved from the environment rather than through
/// `path_provider` so the file can never land in a redirected
/// `Documents`/OneDrive folder.
class DesktopDatabaseInitializer {
  const DesktopDatabaseInitializer._();

  /// Local database filename, shared with the Android build.
  static const String databaseFileName = 'saaty_v2.db';

  /// Folder names that make up `%APPDATA%\Saaty\Saaty\` (vendor, product).
  static const String vendorFolderName = 'Saaty';
  static const String productFolderName = 'Saaty';

  static bool _initialized = false;

  /// Whether [initialize] already ran in this process.
  static bool get isInitialized => _initialized;

  /// Resolves `%APPDATA%\Saaty\Saaty\` for [environment], which defaults to the
  /// process environment.
  static Directory resolveDataDirectory({Map<String, String>? environment}) {
    final env = environment ?? Platform.environment;

    final appData = (env['APPDATA'] ?? '').trim();
    if (appData.isNotEmpty) {
      return Directory(p.join(appData, vendorFolderName, productFolderName));
    }

    final userProfile = (env['USERPROFILE'] ?? '').trim();
    if (userProfile.isNotEmpty) {
      return Directory(
        p.join(
          userProfile,
          'AppData',
          'Roaming',
          vendorFolderName,
          productFolderName,
        ),
      );
    }

    final home = (env['HOME'] ?? '').trim();
    if (home.isNotEmpty) {
      return Directory(
        p.join(home, '.local', 'share', vendorFolderName, productFolderName),
      );
    }

    return Directory(
      p.join(Directory.systemTemp.path, vendorFolderName, productFolderName),
    );
  }

  /// Full path of the local database file inside [directory].
  static String databaseFilePath(Directory directory) =>
      p.join(directory.path, databaseFileName);

  /// Initializes the FFI factory and points `sqflite` at [directory].
  ///
  /// Call once per process, before the first `DatabaseService` read.
  /// [directory] exists so tests can use a temporary folder instead of the
  /// real `%APPDATA%` location.
  static Future<Directory> initialize({Directory? directory}) async {
    final target = directory ?? resolveDataDirectory();
    await target.create(recursive: true);

    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
    await sqflite.databaseFactory.setDatabasesPath(target.path);

    _initialized = true;
    return target;
  }

  /// Test hook: forget that [initialize] ran.
  static void resetForTest() {
    _initialized = false;
  }
}
