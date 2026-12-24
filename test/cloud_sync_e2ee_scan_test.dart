import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';
import 'package:saaty_journal/services/security_service.dart';

/// #35: the remote sample check, and the fail-closed encryption contract.
void main() {
  group('the remote encryption scan', () {
    final cipher = SecurityService.encryptText('سري', 'pass');
    final sessionCipher = SecurityService.encryptText('مهمة', 'pass');

    List<Map<String, dynamic>> entryRows() => [
          {'id': 'plain', 'text': 'عادي', 'updated_at': 1},
          {'id': 'locked', 'text': cipher, 'updated_at': 2},
        ];

    List<Map<String, dynamic>> sessionRows() => [
          {'id': 's1', 'task_text': sessionCipher, 'updated_at': 3},
        ];

    test('finds ciphertext and opens the sample', () {
      final scan = CloudSyncService.evaluateRemoteRows(
        entryRows: entryRows(),
        sessionRows: sessionRows(),
        passphrase: 'pass',
      );

      expect(scan.ok, isTrue);
      expect(scan.anyEncryptedRows, isTrue);
      expect(scan.sampled, isTrue);
      expect(scan.sampleVerified, isTrue);
    });

    test('a wrong passphrase leaves the sample closed', () {
      final scan = CloudSyncService.evaluateRemoteRows(
        entryRows: entryRows(),
        sessionRows: sessionRows(),
        passphrase: 'wrong',
      );

      expect(scan.anyEncryptedRows, isTrue);
      expect(scan.sampleVerified, isFalse);
    });

    test('an account with no ciphertext has nothing to verify', () {
      final scan = CloudSyncService.evaluateRemoteRows(
        entryRows: [
          {'id': 'plain', 'text': 'عادي', 'updated_at': 1},
        ],
        sessionRows: const [],
        passphrase: 'pass',
      );

      expect(scan.anyEncryptedRows, isFalse);
      expect(scan.sampled, isFalse);
      expect(scan.sampleVerified, isFalse);
    });

    test('a missing session table is not an error', () {
      final scan = CloudSyncService.evaluateRemoteRows(
        entryRows: const [],
        sessionRows: const [],
        passphrase: 'pass',
      );

      expect(scan.ok, isTrue);
      expect(scan.anyEncryptedRows, isFalse);
    });
  });

  group('reading what the account holds', () {
    test('a passphrase reads ciphertext even with the switch off', () {
      final cipher = SecurityService.encryptText('سري', 'pass');
      final settings = AppSettings(e2eeEnabled: false, e2eePassphrase: 'pass');

      final guarded = CloudSyncService.guardPulledText(cipher, settings);

      // The switch decides whether this device writes ciphertext, not whether
      // it can read what is already there.
      expect(guarded.text, 'سري');
      expect(guarded.needsPassphrase, isFalse);
    });

    test('no passphrase still refuses ciphertext', () {
      final cipher = SecurityService.encryptText('سري', 'pass');
      final guarded = CloudSyncService.guardPulledText(cipher, AppSettings());

      expect(guarded.text, isNull);
      expect(guarded.needsPassphrase, isTrue);
    });
  });

  group('the encryption contract', () {
    test('a plain text with a passphrase comes back as ciphertext', () {
      final cipher = SecurityService.encryptText('عادي', 'pass');

      expect(cipher.startsWith('ENC3::'), isTrue);
      expect(SecurityService.decryptText(cipher, 'pass'), 'عادي');
    });

    test('an empty passphrase is not an error: it means E2EE is off', () {
      expect(SecurityService.encryptText('عادي', ''), 'عادي');
      expect(SecurityService.tryEncryptText('عادي', ''), 'عادي');
    });

    test('a text that is already encrypted is left alone', () {
      // The v2 and legacy prefixes are the formats the app writes; a text that
      // already carries one is not encrypted a second time.
      expect(SecurityService.encryptText('ENC2::a:b:c', 'pass'), 'ENC2::a:b:c');
      expect(SecurityService.encryptText('ENC::abc', 'pass'), 'ENC::abc');
    });

    test('tryEncryptText hands back ciphertext for a text it can encrypt', () {
      final out = SecurityService.tryEncryptText('عادي', 'pass');

      expect(out, isNotNull);
      expect(out!.startsWith('ENC3::'), isTrue);
      expect(SecurityService.decryptText(out, 'pass'), 'عادي');
    });

    // The branch that turns a failed encryption into
    // [E2eeEncryptionException] has no injectable trigger: with the app's own
    // helpers there is no input that makes the cipher step throw. It is the
    // behaviour change of #35 and it is exercised by the sync loop's catch,
    // not by a unit test here.
  });
}
