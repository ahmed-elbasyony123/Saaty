import 'dart:io';

import 'package:path/path.dart' as p;

/// Resolves the writable per-user application-support folder.
///
/// Roaming AppData is resolved from the environment rather than through
/// `path_provider` so app data can never land in a redirected
/// `Documents`/OneDrive folder. The SQLite database and the procedural SFX
/// cache (`<appSupport>/sfx_cache`, #28) share this one folder.
class AppSupportDirectory {
  const AppSupportDirectory._();

  /// Folder names that make up `%APPDATA%\Saaty\Saaty\` (vendor, product).
  static const String defaultVendorFolderName = 'Saaty';
  static const String defaultProductFolderName = 'Saaty';

  /// Resolves the support folder for [environment], which defaults to the
  /// process environment.
  static Directory resolve({
    Map<String, String>? environment,
    String vendor = defaultVendorFolderName,
    String product = defaultProductFolderName,
  }) {
    final env = environment ?? Platform.environment;

    final appData = (env['APPDATA'] ?? '').trim();
    if (appData.isNotEmpty) {
      return Directory(p.join(appData, vendor, product));
    }

    final userProfile = (env['USERPROFILE'] ?? '').trim();
    if (userProfile.isNotEmpty) {
      return Directory(p.join(userProfile, 'AppData', 'Roaming', vendor, product));
    }

    final home = (env['HOME'] ?? '').trim();
    if (home.isNotEmpty) {
      return Directory(p.join(home, '.local', 'share', vendor, product));
    }

    return Directory(p.join(Directory.systemTemp.path, vendor, product));
  }
}
