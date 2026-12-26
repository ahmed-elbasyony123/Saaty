import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guard tests for Issue #155: uninstall must leave a clean slate on both
/// Android and Windows, with an opt-in keep-data checkbox (unchecked by
/// default) on the Windows Inno Setup uninstaller.
void main() {
  test('AndroidManifest template disables Auto Backup', () {
    final manifest = File('android_config/AndroidManifest.xml').readAsStringSync();
    final appTagMatch = RegExp(r'<application\b[^>]*>', dotAll: true).firstMatch(manifest);
    expect(appTagMatch, isNotNull, reason: 'missing <application> element');
    expect(
      appTagMatch!.group(0),
      contains('android:allowBackup="false"'),
      reason: 'Android auto backup restores DB and Clerk session on reinstall',
    );
  });

  group('installer/saaty.iss uninstall cleanup', () {
    late String iss;

    setUpAll(() {
      iss = File('installer/saaty.iss').readAsStringSync();
    });

    test('stays strictly ASCII-only', () {
      for (var i = 0; i < iss.length; i++) {
        expect(
          iss.codeUnitAt(i),
          lessThanOrEqualTo(127),
          reason: 'non-ASCII character at index $i: ${iss[i]}',
        );
      }
    });

    test('does not claim user data is never touched on uninstall', () {
      expect(
        iss.toLowerCase(),
        isNot(contains('never touched')),
        reason: 'stale comment contradicts uninstall cleanup in [Code]',
      );
    });

    test('offers opt-in keep-data checkbox unchecked by default', () {
      expect(iss, contains('KeepUserData: Boolean;'));
      expect(iss, contains('KeepUserData := False;'));
      expect(iss, contains('TNewCheckBox'));
      expect(iss, contains("KeepCheck.Caption := 'Keep my Saaty data (journals, goals, settings)';"));
      expect(iss, contains('KeepCheck.Checked := False;'));
      expect(iss, contains('if not UninstallSilent() then'));
      expect(iss, contains('Form.ShowModal() <> mrOk'));
    });

    test('handles both Inno Setup <6.6 and 6.6+ CreateCustomForm signatures', () {
      expect(iss, contains('#if VER >= EncodeVer(6, 6)'));
      expect(iss, contains('CreateCustomForm(440, 170, False, True)'));
      expect(iss, contains('CreateCustomForm();'));
    });

    test('stops running Saaty and deletes user data folders unless kept', () {
      expect(iss, contains('function InitializeUninstall(): Boolean;'));
      expect(iss, contains('StopRunningSaaty()'));
      expect(iss, contains('procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);'));
      expect(iss, contains('usPostUninstall'));
      expect(iss, contains('not KeepUserData'));
      expect(iss, contains(r"DelTree(ExpandConstant('{userappdata}\Saaty'), True, True, True);"));
      expect(iss, contains(r"DelTree(ExpandConstant('{localappdata}\Saaty'), True, True, True);"));
    });
  });
}
