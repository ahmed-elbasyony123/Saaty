import 'package:url_launcher/url_launcher.dart';

/// Seam: handing a URL to the user's default browser.
///
/// Faked in unit tests so an OAuth test never opens a real browser window.
abstract class BrowserLauncher {
  /// Returns true when the URL was handed to the system browser.
  Future<bool> open(Uri uri);
}

/// Opens the authorization URL in the system browser (never an embedded
/// web view, as RFC 8252 §8.12 requires).
class ExternalBrowserLauncher implements BrowserLauncher {
  const ExternalBrowserLauncher();

  @override
  Future<bool> open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
