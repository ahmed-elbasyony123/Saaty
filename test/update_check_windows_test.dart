import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saaty_journal/services/update_check_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A `/releases/latest` payload shaped like GitHub's: one asset per platform,
/// plus the blockmap GitHub adds next to an installer.
String _releaseJson({
  String tag = 'v1.9.0',
  bool withInstaller = true,
}) {
  final assets = <Map<String, Object?>>[
    {
      'name': 'Saaty-Android-arm64.apk',
      'browser_download_url':
          'https://github.com/o/r/releases/download/$tag/Saaty-Android-arm64.apk',
    },
    {
      'name': 'Saaty-Windows-Portable.zip',
      'browser_download_url':
          'https://github.com/o/r/releases/download/$tag/Saaty-Windows-Portable.zip',
    },
    if (withInstaller)
      {
        'name': 'Saaty-Windows-Setup.exe',
        'browser_download_url':
            'https://github.com/o/r/releases/download/$tag/Saaty-Windows-Setup.exe',
      },
    {
      'name': 'Saaty-Windows-Setup.exe.blockmap',
      'browser_download_url':
          'https://github.com/o/r/releases/download/$tag/Saaty-Windows-Setup.exe.blockmap',
    },
  ];
  return jsonEncode({
    'tag_name': tag,
    'html_url': 'https://github.com/o/r/releases/tag/$tag',
    'body': '',
    'assets': assets,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  group('windowsInstallerUrl', () {
    test('picks the installer asset out of a full release payload', () {
      final decoded = jsonDecode(_releaseJson()) as Map<String, dynamic>;
      expect(
        UpdateCheckService.windowsInstallerUrl(decoded['assets']),
        'https://github.com/o/r/releases/download/v1.9.0/Saaty-Windows-Setup.exe',
      );
    });

    test('does not confuse the blockmap or the portable zip with it', () {
      final assets = [
        {
          'name': 'Saaty-Windows-Setup.exe.blockmap',
          'browser_download_url': 'https://x/blockmap',
        },
        {
          'name': 'Saaty-Windows-Portable.zip',
          'browser_download_url': 'https://x/portable',
        },
      ];
      expect(UpdateCheckService.windowsInstallerUrl(assets), isNull);
    });

    test('matches the asset name case-insensitively', () {
      final assets = [
        {
          'name': 'saaty-windows-setup.EXE',
          'browser_download_url': 'https://x/lower',
        },
      ];
      expect(UpdateCheckService.windowsInstallerUrl(assets), 'https://x/lower');
    });

    test('returns null for a missing, empty or malformed assets list', () {
      expect(UpdateCheckService.windowsInstallerUrl(null), isNull);
      expect(UpdateCheckService.windowsInstallerUrl(<dynamic>[]), isNull);
      expect(UpdateCheckService.windowsInstallerUrl('nope'), isNull);
      expect(
        UpdateCheckService.windowsInstallerUrl([
          {'name': 'Saaty-Windows-Setup.exe', 'browser_download_url': ''},
        ]),
        isNull,
      );
    });
  });

  group('platform identity', () {
    test('the User-Agent names the platform and the running version', () {
      expect(
        UpdateCheckService.userAgentFor(UpdatePlatform.windows),
        'Saaty-Windows/$kCurrentAppVersion',
      );
      expect(
        UpdateCheckService.userAgentFor(UpdatePlatform.android),
        'Saaty-Android/$kCurrentAppVersion',
      );
    });

    test('currentPlatform follows the host platform', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(UpdateCheckService.currentPlatform, UpdatePlatform.windows);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(UpdateCheckService.currentPlatform, UpdatePlatform.android);
    });
  });

  group('checkForUpdate on Windows', () {
    test('sends the Windows User-Agent and downloads the installer', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(_releaseJson(), 200);
      });

      final info = await UpdateCheckService.checkForUpdate(
        force: true,
        repoOverride: 'o/r',
        client: client,
        platform: UpdatePlatform.windows,
      );

      expect(
        captured.headers['User-Agent'],
        'Saaty-Windows/$kCurrentAppVersion',
      );
      expect(info, isNotNull);
      expect(info!.latestVersion, '1.9.0');
      expect(
        info.downloadUrl,
        'https://github.com/o/r/releases/download/v1.9.0/Saaty-Windows-Setup.exe',
      );
      expect(info.releaseUrl, 'https://github.com/o/r/releases/tag/v1.9.0');
      expect(info.hasDirectInstaller, isTrue);
    });

    test('falls back to the release page when the tag has no installer',
        () async {
      final client = MockClient(
        (_) async => http.Response(_releaseJson(withInstaller: false), 200),
      );

      final info = await UpdateCheckService.checkForUpdate(
        force: true,
        repoOverride: 'o/r',
        client: client,
        platform: UpdatePlatform.windows,
      );

      expect(info, isNotNull);
      expect(info!.downloadUrl, info.releaseUrl);
      expect(info.hasDirectInstaller, isFalse);
    });
  });

  group('checkForUpdate on Android', () {
    test('keeps the release page and the Android User-Agent', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(_releaseJson(), 200);
      });

      final info = await UpdateCheckService.checkForUpdate(
        force: true,
        repoOverride: 'o/r',
        client: client,
        platform: UpdatePlatform.android,
      );

      expect(
        captured.headers['User-Agent'],
        'Saaty-Android/$kCurrentAppVersion',
      );
      expect(info, isNotNull);
      expect(info!.downloadUrl, info.releaseUrl);
      expect(info.hasDirectInstaller, isFalse);
    });
  });
}
