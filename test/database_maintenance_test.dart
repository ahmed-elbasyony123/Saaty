import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/database_service.dart';

void main() {
  const dayMs = 24 * 60 * 60 * 1000;

  group('tombstone purge', () {
    test('tombstones stay for 30 days then expire', () {
      const now = 100 * dayMs;
      expect(DatabaseService.tombstoneRetentionDays, 30);
      expect(DatabaseService.isTombstoneExpired(now - 29 * dayMs, now), isFalse);
      expect(DatabaseService.isTombstoneExpired(now - 30 * dayMs, now), isFalse);
      expect(DatabaseService.isTombstoneExpired(now - 31 * dayMs, now), isTrue);
    });

    test('a live row is never expired', () {
      expect(DatabaseService.isTombstoneExpired(null, 100 * dayMs), isFalse);
    });

    test('cutoff is 30 days before now', () {
      const now = 50 * dayMs;
      expect(DatabaseService.tombstoneCutoffMs(now), 20 * dayMs);
    });
  });
}
