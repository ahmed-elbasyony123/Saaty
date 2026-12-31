import 'dart:convert';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'app_log.dart';

/// Current semantic version of the app (kept in sync with pubspec.yaml via
/// `--dart-define=APP_VERSION=...` in CI; unit-tested against pubspec.yaml).
const String kCurrentAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.9.11',
);

/// Current build number of the app (kept in sync with pubspec.yaml via
/// `--dart-define=APP_BUILD=...` in CI; unit-tested against pubspec.yaml).
const String kCurrentAppBuild = String.fromEnvironment(
  'APP_BUILD',
  defaultValue: '35',
);

/// GitHub repository (`owner/repo`) injected at build time via
/// `--dart-define=GITHUB_REPO=owner/repo`.
const String kGitHubRepo = String.fromEnvironment(
  'GITHUB_REPO',
  defaultValue: '',
);

/// Release asset that carries the per-user Windows installer (#38). The
/// release workflow publishes exactly this name, and a Windows update check
/// looks for it before falling back to the release page.
const String kWindowsInstallerAssetName = 'Saaty-Windows-Setup.exe';

/// Which platform's release asset an update check should look for.
enum UpdatePlatform { android, windows }

class UpdateInfo {
  final String latestVersion;

  /// The GitHub release page. Portable Windows users download the zip from
  /// here, so it stays available even when [downloadUrl] is an installer.
  final String releaseUrl;

  /// The best download for this platform: the `Saaty-Windows-Setup.exe` asset
  /// on Windows, the release page everywhere else.
  final String downloadUrl;

  const UpdateInfo({
    required this.latestVersion,
    required this.releaseUrl,
    String? downloadUrl,
  }) : downloadUrl = downloadUrl ?? releaseUrl;

  /// True when [downloadUrl] points straight at the Windows installer, which
  /// means the release page is still worth offering for portable-zip users.
  bool get hasDirectInstaller => downloadUrl != releaseUrl;
}

class UpdateCheckService {
  static const String _lastCheckMsKey = 'saaty_last_update_check_ms_v1';
  static const String _dismissedVersionKey = 'saaty_dismissed_update_ver_v1';
  static const Duration _autoCheckInterval = Duration(hours: 24);

  static bool get isConfigured => kGitHubRepo.trim().isNotEmpty;

  /// True only for HTTPS GitHub release pages or release asset hosts.
  static bool isTrustedUpdateUrl(String rawUrl, {String? repo}) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host == 'objects.githubusercontent.com' ||
        host == 'release-assets.githubusercontent.com') {
      return true;
    }
    if (host == 'github.com') {
      final effectiveRepo = (repo ?? kGitHubRepo).trim().toLowerCase();
      if (effectiveRepo.isEmpty) {
        return uri.path.toLowerCase().contains('/releases/');
      }
      return uri.path.toLowerCase().startsWith('/$effectiveRepo/');
    }
    return false;
  }

  /// The platform whose release asset this build should look for.
  static UpdatePlatform get currentPlatform =>
      defaultTargetPlatform == TargetPlatform.windows
          ? UpdatePlatform.windows
          : UpdatePlatform.android;

  /// GitHub asks every client to identify itself, and a release carries one
  /// asset per platform, so the platform belongs in the identity.
  static String userAgentFor(UpdatePlatform platform) =>
      platform == UpdatePlatform.windows
          ? 'Saaty-Windows/$kCurrentAppVersion'
          : 'Saaty-Android/$kCurrentAppVersion';

  /// The `browser_download_url` of the Windows installer inside a release's
  /// `assets` array, or null when that release does not carry one.
  static String? windowsInstallerUrl(Object? assets) {
    if (assets is! List) return null;
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = (asset['name'] as String? ?? '').trim();
      if (name.toLowerCase() != kWindowsInstallerAssetName.toLowerCase()) {
        continue;
      }
      final url = (asset['browser_download_url'] as String? ?? '').trim();
      if (url.isNotEmpty) return url;
    }
    return null;
  }

  /// Strips leading `v`/`V`, build metadata (`+...`), and pre-release (`-...`)
  /// and parses numeric segments `[major, minor, patch]`.
  static List<int> _parseSemver(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx != -1) cleaned = cleaned.substring(0, plusIdx);
    final dashIdx = cleaned.indexOf('-');
    if (dashIdx != -1) cleaned = cleaned.substring(0, dashIdx);
    final parts = cleaned.split('.');
    return List<int>.generate(
      3,
      (i) => i < parts.length ? (int.tryParse(parts[i].trim()) ?? 0) : 0,
    );
  }

  /// Returns true when [latest] represents a strictly higher semver than [current].
  static bool isNewerVersion(String current, String latest) {
    final c = _parseSemver(current);
    final l = _parseSemver(latest);
    for (int i = 0; i < 3; i++) {
      if (l[i] != c[i]) return l[i] > c[i];
    }
    return false;
  }

  /// Checks GitHub Releases for a newer version of Saaty.
  /// Automatic checks (`force == false`) are throttled to once every 24 hours
  /// and respect any previously dismissed version.
  static Future<UpdateInfo?> checkForUpdate({
    bool force = false,
    String? repoOverride,
    http.Client? client,
    UpdatePlatform? platform,
  }) async {
    final target = platform ?? currentPlatform;
    final repo = (repoOverride ?? kGitHubRepo).trim();
    if (repo.isEmpty) return null;

    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {}

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!force && prefs != null) {
      final lastMs = prefs.getInt(_lastCheckMsKey) ?? 0;
      if (lastMs > 0 &&
          (nowMs - lastMs) < _autoCheckInterval.inMilliseconds) {
        return null;
      }
    }

    final httpClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final uri = Uri.parse('https://api.github.com/repos/$repo/releases/latest');
      final res = await httpClient.get(
        uri,
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': userAgentFor(target),
        },
      ).timeout(const Duration(seconds: 10));

      if (prefs != null) {
        await prefs.setInt(_lastCheckMsKey, nowMs);
      }

      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      if (data is! Map<String, dynamic>) return null;

      final tagName = (data['tag_name'] as String? ?? '').trim();
      final htmlUrl = (data['html_url'] as String? ?? '').trim();
      if (tagName.isEmpty ||
          htmlUrl.isEmpty ||
          !isTrustedUpdateUrl(htmlUrl, repo: repo)) {
        return null;
      }

      final normalizedLatest =
          (tagName.startsWith('v') || tagName.startsWith('V'))
              ? tagName.substring(1)
              : tagName;

      if (!isNewerVersion(kCurrentAppVersion, normalizedLatest)) {
        return null;
      }

      if (!force && prefs != null) {
        final dismissed = prefs.getString(_dismissedVersionKey);
        if (dismissed == normalizedLatest) return null;
      }

      final candidateDownload = target == UpdatePlatform.windows
          ? windowsInstallerUrl(data['assets'])
          : null;
      final trustedDownload = (candidateDownload != null &&
              isTrustedUpdateUrl(candidateDownload, repo: repo))
          ? candidateDownload
          : null;

      return UpdateInfo(
        latestVersion: normalizedLatest,
        releaseUrl: htmlUrl,
        downloadUrl: trustedDownload,
      );
    } catch (e, st) {
      logError('updateCheck', e, st);
      return null;
    } finally {
      if (shouldClose) httpClient.close();
    }
  }

  static Future<void> dismissVersion(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dismissedVersionKey, version.trim());
    } catch (_) {}
  }
}
