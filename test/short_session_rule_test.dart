import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/home/session_end_action.dart';
import 'package:saaty_journal/services/streak_service.dart';

void main() {
  group('a session under 25 minutes is time and nothing else', () {
    test('earns no XP at any duration below the floor', () {
      for (final minutes in <int>[1, 5, 12, 24]) {
        expect(
          StreakService.calculatePomodoroXp(durationMinutes: minutes),
          0,
          reason: '$minutes minutes must not earn XP',
        );
        expect(
          StreakService.calculatePomodoroXp(
            durationMinutes: minutes,
            hardMode: true,
            currentStreak: 40,
          ),
          0,
          reason: 'no bonus may reopen the gate at $minutes minutes',
        );
      }
    });

    test('earns XP from the floor up', () {
      expect(
        StreakService.calculatePomodoroXp(
          durationMinutes: StreakService.minStreakSessionMinutes,
        ),
        greaterThan(0),
      );
      expect(StreakService.calculatePomodoroXp(durationMinutes: 50),
          greaterThan(StreakService.calculatePomodoroXp(durationMinutes: 25)));
    });

    test('a zero or negative duration is not a session either', () {
      expect(StreakService.calculatePomodoroXp(durationMinutes: 0), 0);
      expect(StreakService.calculatePomodoroXp(durationMinutes: -30), 0);
    });

    test('the floor is still the one the streak uses', () {
      expect(StreakService.minStreakSessionMinutes, 25);
    });
  });

  group('the cancel confirmation tells the truth about a short session', () {
    test('a short session is recorded as time, without XP or streak', () {
      final body = cancelSessionConfirmBody(isShortSession: true);
      expect(body, contains('كوقت بس'));
      expect(body, contains('XP'));
      expect(body, contains('السلسلة'));
      expect(
        body,
        contains(countWithUnit(StreakService.minStreakSessionMinutes, 'دقيقة')),
        reason: 'the number and its unit must stay unbreakable (#170)',
      );
    });

    test('a longer session is recorded as cancelled, not lost', () {
      final body = cancelSessionConfirmBody(isShortSession: false);
      expect(body, contains('ملغية'));
      expect(
        body,
        isNot(contains('لن يتم حفظها')),
        reason: 'the row is written, so the copy may not claim otherwise',
      );
      expect(body, isNot(contains('كوقت بس')));
    });
  });
}
