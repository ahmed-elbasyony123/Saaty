import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/settings_service.dart';

void main() {
  group('migrateTotalPomodoros', () {
    test('old user gets today pomodoros copied once', () {
      final res = SettingsService.migrateTotalPomodoros(
        totalPomodoros: 0,
        todayPomodoros: 3,
        alreadyMigrated: false,
      );
      expect(res.total, 3);
      expect(res.migrated, isTrue);
    });

    test('already migrated user is not changed', () {
      final res = SettingsService.migrateTotalPomodoros(
        totalPomodoros: 5,
        todayPomodoros: 2,
        alreadyMigrated: true,
      );
      expect(res.total, 5);
      expect(res.migrated, isTrue);
    });

    test('non-zero lifetime total is kept as is', () {
      final res = SettingsService.migrateTotalPomodoros(
        totalPomodoros: 12,
        todayPomodoros: 4,
        alreadyMigrated: false,
      );
      expect(res.total, 12);
      expect(res.migrated, isTrue);
    });

    test('new user with no pomodoros stays at zero', () {
      final res = SettingsService.migrateTotalPomodoros(
        totalPomodoros: 0,
        todayPomodoros: 0,
        alreadyMigrated: false,
      );
      expect(res.total, 0);
      expect(res.migrated, isTrue);
    });
  });
}
