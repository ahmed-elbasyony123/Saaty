import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import 'app_support_directory.dart';
import 'platform_capabilities.dart';

/// Where Clerk's session cache lives, per platform.
///
/// The desktop folder is the one the app's own data uses (`%APPDATA%\Saaty\
/// Saaty` on Windows), resolved from the environment so it never lands in a
/// redirected Documents folder.
///
/// On a phone or tablet that resolution is wrong twice over: `APPDATA` and
/// `USERPROFILE` do not exist, `HOME` is not the app's sandbox, and nothing
/// creates the folder - only [DesktopDatabaseInitializer] does, and it is
/// gated to desktop. The session was therefore written to a path that could
/// not be created, the write threw inside a timer, and the sign-in never
/// survived the app being killed. Mobile gets the support directory the
/// platform actually provides for the app, created on demand.
abstract final class ClerkSessionDirectory {
  /// File name inside the folder. Unchanged from Clerk's own default so a
  /// session written by an older build is still read.
  static const String fileName = 'clerk_sdk.json';

  /// Folder name under the platform's application-support directory on mobile.
  static const String mobileFolderName = 'clerk';

  /// Resolves the folder for [capabilities], which defaults to the running
  /// platform. [mobileSupport] and [environment] exist so the resolution can be
  /// tested without a device.
  ///
  /// [mobileSupport] defaults to sqflite's databases folder, which is
  /// `/data/user/0/<package>/databases` on Android and the app's sandbox on
  /// iOS: private to the app, outside the cache, and already created by the
  /// system.
  static Future<Directory> resolve({
    PlatformCapabilities? capabilities,
    Future<Directory> Function()? mobileSupport,
    Map<String, String>? environment,
  }) async {
    final caps = capabilities ?? PlatformCapabilities.current();
    if (caps.isDesktop) {
      return AppSupportDirectory.resolve(environment: environment);
    }
    final support = await (mobileSupport ?? _platformDatabasesFolder)();
    return Directory(p.join(support.path, mobileFolderName));
  }
}

Future<Directory> _platformDatabasesFolder() async =>
    Directory(await getDatabasesPath());
