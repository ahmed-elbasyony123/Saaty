import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';

JournalEntry _entry({
  String id = 'e1',
  String text = 'عمل',
  int updatedAt = 100,
  int? deletedAt,
}) =>
    JournalEntry(
      id: id,
      date: '2026-01-01',
      hour: 9,
      text: text,
      category: 'عمل',
      mood: '🔥',
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );

void main() {
  group('sync conflict rules', () {
    test('local wins when the server copy is missing or older', () {
      expect(CloudSyncService.localIsNewer(100, null), isTrue);
      expect(CloudSyncService.localIsNewer(101, 100), isTrue);
      expect(CloudSyncService.localIsNewer(100, 100), isFalse);
      expect(CloudSyncService.localIsNewer(99, 100), isFalse);
    });

    test('remote wins when the local copy is missing or older', () {
      expect(CloudSyncService.remoteIsNewer(100, null), isTrue);
      expect(CloudSyncService.remoteIsNewer(101, 100), isTrue);
      expect(CloudSyncService.remoteIsNewer(100, 100), isFalse);
      expect(CloudSyncService.remoteIsNewer(99, 100), isFalse);
    });
  });

  group('entryToRemote / entryFromRemote', () {
    test('round trip without encryption', () {
      final settings = AppSettings(syncUserId: 'user-1');
      final row = CloudSyncService.entryToRemote(_entry(text: 'عمل'), settings);
      expect(row['user_id'], 'user-1');
      expect(row['deleted_at'], isNull);

      final back = CloudSyncService.entryFromRemote(row, settings);
      expect(back.id, 'e1');
      expect(back.text, 'عمل');
      expect(back.updatedAt, 100);
      expect(back.isDeleted, isFalse);
    });

    test('E2EE encrypts on upload and decrypts on download', () {
      final settings = AppSettings(e2eeEnabled: true, e2eePassphrase: 'pass');
      final row = CloudSyncService.entryToRemote(_entry(text: 'سري'), settings);
      expect(row['text'], isNot('سري'));
      expect((row['text'] as String).startsWith('ENC3::'), isTrue);
      expect(CloudSyncService.entryFromRemote(row, settings).text, 'سري');
    });

    test('a deleted entry uploads as a tombstone with no text', () {
      final settings = AppSettings();
      final row = CloudSyncService.entryToRemote(
        _entry(text: 'سري جداً', updatedAt: 200, deletedAt: 200),
        settings,
      );
      expect(row['text'], '');
      expect(row['deleted_at'], 200);

      final back = CloudSyncService.entryFromRemote(row, settings);
      expect(back.isDeleted, isTrue);
      expect(back.text, '');
    });
  });
}
