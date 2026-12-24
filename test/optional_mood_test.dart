import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/ai_autopilot_service.dart';
import 'package:saaty_journal/services/health_coach_service.dart';
import 'package:saaty_journal/services/weekly_stats_service.dart';

JournalEntry _entry({
  String id = 'e1',
  String date = '2026-01-05',
  int hour = 9,
  String? mood,
  String category = 'عمل',
  int? updatedAt,
}) =>
    JournalEntry(
      id: id,
      date: date,
      hour: hour,
      text: 'شغل',
      category: category,
      mood: mood,
      updatedAt: updatedAt ?? 100,
    );

void main() {
  group('a mood is optional', () {
    test('an entry with no mood has no focus score', () {
      final entry = _entry();
      expect(entry.mood, isNull);
      expect(entry.focusScore, isNull);
    });

    test('an unknown emoji scores nothing instead of an assumed average', () {
      expect(_entry(mood: '🙂').focusScore, isNull);
      expect(_entry(mood: '🔥').focusScore, 4);
      expect(_entry(mood: '😴').focusScore, 1);
    });

    test('a new entry saves as a user entry with no observed_at guess', () {
      final map = _entry().toDbMap();
      expect(map['mood'], isNull);
      expect(map['source'], JournalEntry.sourceUser);
      expect(map['observed_at'], isNull);
    });

    test('a stored entry round-trips its null mood', () {
      final back = JournalEntry.fromDbMap(_entry().toDbMap());
      expect(back.mood, isNull);
      expect(back.focusScore, isNull);
    });

    test('a row written before v10 is marked legacy, not trusted', () {
      final back = JournalEntry.fromDbMap({
        'id': 'e_old',
        'date': '2025-12-01',
        'hour': 9,
        'text': 'قديم',
        'category': 'عمل',
        'mood': '😊',
        'updated_at': 5,
      });
      expect(back.source, JournalEntry.sourceLegacy);
      // The emoji is still shown, but nothing claims it was chosen.
      expect(back.mood, '😊');
    });
  });

  group('sleep is optional', () {
    test('a day with no sleep logged has no sleep value', () {
      final log = HealthLog.fromDbMap({
        'date': '2026-01-05',
        'sleep_hours': null,
        'steps': 0,
        'activity_minutes': 0,
        'updated_at': 1,
      });
      expect(log.sleepHours, isNull);
    });

    test('no sleep logged never reads as a seven-hour night', () {
      final log = HealthLog(
        date: '2026-01-05',
        steps: 0,
        activityMinutes: 0,
      );
      expect(log.sleepHours, isNull);
    });
  });

  group('readers drop entries with no mood', () {
    test('the weekly average is over the entries that have a mood', () {
      final stats = WeeklyStatsService.computeStats(
        [
          _entry(id: 'a', mood: '🔥'),
          _entry(id: 'b', mood: null),
        ],
        start: DateTime(2026, 1, 5),
        endExclusive: DateTime(2026, 1, 6),
      );
      expect(stats.avgFocus, 4.0);
    });

    test('a week with no moods at all has no average, not zero', () {
      final stats = WeeklyStatsService.computeStats(
        [_entry(id: 'a')],
        start: DateTime(2026, 1, 5),
        endExclusive: DateTime(2026, 1, 6),
      );
      expect(stats.avgFocus, isNull);
    });

    test('sleep vs focus does not count a moodless day in either bucket', () {
      final analysis = HealthCoachService.analyzeSleepFocus(
        healthLogs: [
          HealthLog(
            date: '2026-01-05',
            sleepHours: 8,
            steps: 0,
            activityMinutes: 0,
          ),
        ],
        entries: [_entry(id: 'a', date: '2026-01-05', mood: null)],
        now: DateTime(2026, 1, 6),
      );
      expect(analysis.isCollecting, isTrue);
    });
  });

  group('auto classification', () {
    test('says nothing about mood when the text says nothing', () {
      final auto = AiAutoPilotService.classifyText('اجتماع مع الفريق', const []);
      expect(auto.mood, isNull);
    });

    test('still reads a mood the user actually wrote', () {
      final auto = AiAutoPilotService.classifyText('خلصت المهمة وأنا مركز', const []);
      expect(auto.mood, '🔥');
    });
  });
}
