import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';
import 'package:saaty_journal/services/security_service.dart';

Map<String, dynamic> _row(String text) => {
      'id': 'e1',
      'date': '2026-12-24',
      'hour': 21,
      'text': text,
      'category': 'دراسة',
      'mood': '😊',
      'updated_at': 100,
    };

void main() {
  group('E2EE pull guard', () {
    test('recognises every encrypted prefix the app has written', () {
      expect(CloudSyncService.looksEncrypted('ENC::abc'), isTrue);
      expect(CloudSyncService.looksEncrypted('ENC2::a:b:c'), isTrue);
      expect(CloudSyncService.looksEncrypted('ENC3::20000:a:b:c:d'), isTrue);
      expect(CloudSyncService.looksEncrypted('عادي'), isFalse);
    });

    test('refuses ciphertext when no passphrase is set', () {
      final settings = AppSettings();
      final cipher = SecurityService.encryptText('سري', 'pass');
      final guarded = CloudSyncService.guardPulledText(cipher, settings);
      expect(guarded.text, isNull);
      expect(guarded.needsPassphrase, isTrue);
    });

    test('refuses ciphertext when the passphrase is wrong', () {
      final settings = AppSettings(e2eeEnabled: true, e2eePassphrase: 'nope');
      final cipher = SecurityService.encryptText('سري', 'pass');
      final guarded = CloudSyncService.guardPulledText(cipher, settings);
      expect(guarded.text, isNull);
      expect(guarded.needsPassphrase, isTrue);
    });

    test('opens ciphertext with the right passphrase', () {
      final settings = AppSettings(e2eeEnabled: true, e2eePassphrase: 'pass');
      final cipher = SecurityService.encryptText('سري', 'pass');
      final guarded = CloudSyncService.guardPulledText(cipher, settings);
      expect(guarded.text, 'سري');
      expect(guarded.needsPassphrase, isFalse);
    });

    test('a guarded entry is refused rather than stored as ciphertext', () {
      final cipher = SecurityService.encryptText('سري', 'pass');
      final result = CloudSyncService.entryFromRemoteGuarded(
        _row(cipher),
        AppSettings(),
      );
      expect(result.entry, isNull);
      expect(result.needsPassphrase, isTrue);
    });

    test('a plaintext row still comes through', () {
      final result = CloudSyncService.entryFromRemoteGuarded(
        _row('عادي'),
        AppSettings(),
      );
      expect(result.entry?.text, 'عادي');
      expect(result.needsPassphrase, isFalse);
    });

    test('a tombstone is kept even though its text is empty', () {
      final row = _row('')..['deleted_at'] = 200;
      final result = CloudSyncService.entryFromRemoteGuarded(row, AppSettings());
      expect(result.entry?.isDeleted, isTrue);
      expect(result.needsPassphrase, isFalse);
    });
  });
}
