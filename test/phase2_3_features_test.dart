import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/streak_service.dart';
import 'package:saaty_journal/services/update_check_service.dart';

void main() {
  group('UpdateCheckService.isNewerVersion', () {
    test('detects newer major, minor, and patch versions', () {
      expect(UpdateCheckService.isNewerVersion('1.5.0', '1.5.1'), isTrue);
      expect(UpdateCheckService.isNewerVersion('1.5.0', 'v1.6.0'), isTrue);
      expect(UpdateCheckService.isNewerVersion('1.5.0', 'V2.0.0'), isTrue);
      expect(UpdateCheckService.isNewerVersion('1.5.0+8', '1.5.1+9'), isTrue);
      expect(UpdateCheckService.isNewerVersion('1.5.0', '1.6.0-beta.1'), isTrue);
    });

    test('returns false for equal or older versions', () {
      expect(UpdateCheckService.isNewerVersion('1.5.0', '1.5.0'), isFalse);
      expect(UpdateCheckService.isNewerVersion('1.5.0', 'v1.5.0+10'), isFalse);
      expect(UpdateCheckService.isNewerVersion('1.5.0', '1.4.9'), isFalse);
      expect(UpdateCheckService.isNewerVersion('2.0.0', '1.9.9'), isFalse);
    });
  });

  group('App version defaults', () {
    test('match pubspec.yaml version and build number', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(
        r'^version:\s*([^\s+]+)\+(\d+)\s*$',
        multiLine: true,
      ).firstMatch(pubspec);
      expect(match, isNotNull, reason: 'pubspec.yaml must define version: X.Y.Z+B');
      expect(kCurrentAppVersion, match!.group(1));
      expect(kCurrentAppBuild, match.group(2));
    });
  });

  group('StreakService monthly free repair', () {
    final now = DateTime(2026, 6, 15, 14, 0);
    final twoDaysAgoKey = formatDateKey(DateTime(2026, 6, 13));
    final yesterdayKey = formatDateKey(DateTime(2026, 6, 14));

    PomodoroSession sessionFor(String dateKey) => PomodoroSession(
          id: 'p_$dateKey',
          date: dateKey,
          startedAt: DateTime.parse(dateKey).millisecondsSinceEpoch,
          durationMinutes: 25,
          endedReason: PomodoroSession.reasonCompleted,
          xpEarned: 55,
        );

    JournalEntry entryFor(String dateKey) => JournalEntry(
          id: 'e_$dateKey',
          date: dateKey,
          hour: 10,
          text: 'عمل مركّز',
          category: 'عمل',
          mood: '🔥',
        );

    test('allows repair when yesterday was missed and 2 days ago had a session',
        () {
      final canRepair = StreakService.canRepairStreak(
        entries: const [],
        pomodoroSessions: [sessionFor(twoDaysAgoKey)],
        lastRepairMonth: null,
        now: now,
      );
      expect(canRepair, isTrue);
    });

    test('ignores manual entries and habit check-ins for repair eligibility',
        () {
      expect(
        StreakService.canRepairStreak(
          entries: [entryFor(twoDaysAgoKey)],
          habitCheckins: [
            HabitCheckin.forDay(habitId: 'h1', date: twoDaysAgoKey),
          ],
          lastRepairMonth: null,
          now: now,
        ),
        isFalse,
      );
      expect(
        StreakService.canRepairStreak(
          entries: [entryFor(yesterdayKey)],
          pomodoroSessions: [sessionFor(twoDaysAgoKey)],
          lastRepairMonth: null,
          now: now,
        ),
        isTrue,
      );
    });

    test('blocks repair when already used in the current calendar month', () {
      final canRepair = StreakService.canRepairStreak(
        entries: const [],
        pomodoroSessions: [sessionFor(twoDaysAgoKey)],
        lastRepairMonth: StreakService.monthKeyFor(now),
        now: now,
      );
      expect(canRepair, isFalse);
    });

    test('allows repair again in a new calendar month', () {
      final canRepair = StreakService.canRepairStreak(
        entries: const [],
        pomodoroSessions: [sessionFor(twoDaysAgoKey)],
        lastRepairMonth: '2026-05',
        now: now,
      );
      expect(canRepair, isTrue);
    });

    test('blocks repair when yesterday already has activity or 2 days ago does not', () {
      expect(
        StreakService.canRepairStreak(
          entries: const [],
          pomodoroSessions: [
            sessionFor(twoDaysAgoKey),
            sessionFor(yesterdayKey),
          ],
          lastRepairMonth: null,
          now: now,
        ),
        isFalse,
      );
      expect(
        StreakService.canRepairStreak(
          entries: const [],
          lastRepairMonth: null,
          now: now,
        ),
        isFalse,
      );
    });

    test('buildRepairEntry creates a valid repair entry dated yesterday', () {
      final repair = StreakService.buildRepairEntry(now: now);
      expect(repair.date, yesterdayKey);
      expect(repair.id, 'repair_$yesterdayKey');
      expect(repair.source, JournalEntry.sourceAi);
      expect(repair.text.isNotEmpty, isTrue);
    });
  });

  group('AppSettings foregroundTimerServiceEnabled', () {
    test('defaults to false and round-trips through JSON and copyWith', () {
      final base = AppSettings();
      expect(base.foregroundTimerServiceEnabled, isFalse);

      final enabled = base.copyWith(foregroundTimerServiceEnabled: true);
      expect(enabled.foregroundTimerServiceEnabled, isTrue);

      final restored = AppSettings.fromJson(enabled.toJson());
      expect(restored.foregroundTimerServiceEnabled, isTrue);
    });
  });
}
