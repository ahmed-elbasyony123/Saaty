import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/models/signal_coverage.dart';
import 'package:saaty_journal/services/ai_autopilot_service.dart';
import 'package:saaty_journal/services/health_coach_service.dart';

JournalEntry _entry(
  DateTime day, {
  int hour = 9,
  String category = 'عمل',
  String mood = '🔥',
  String text = 'شغل',
}) =>
    JournalEntry(
      id: 'e_${day.millisecondsSinceEpoch}_${hour}_$category',
      date: formatDateKey(day),
      hour: hour,
      text: text,
      category: category,
      mood: mood,
    );

HealthLog _sleep(DateTime day, double hours) => HealthLog(
      date: formatDateKey(day),
      sleepHours: hours,
      steps: 0,
      activityMinutes: 0,
    );

void main() {
  final now = DateTime(2026, 3, 20, 18);

  group('SignalCoverage', () {
    test('counts distinct days, work hours and consecutive runs', () {
      final entries = [
        _entry(now, hour: 9),
        _entry(now, hour: 10),
        _entry(now, hour: 10, category: 'راحة', mood: '😐'),
        _entry(now.subtract(const Duration(days: 1)), hour: 9),
        _entry(now.subtract(const Duration(days: 1)), hour: 14, category: 'تشتت'),
      ];
      final coverage = SignalCoverage.from(
        entries: entries,
        healthLogs: const [],
        now: now,
      );
      expect(coverage.loggedDays, 2);
      expect(coverage.workStudyDays, 2);
      expect(coverage.workStudyEntries, 3); // the راحة hour is not work
      expect(coverage.consecutiveRunDays, 1);
      expect(coverage.distractionEntries, 1);
      expect(coverage.distractionDays, 1);
      // Only work/study hours compete for the peak: hour 9 has two, hour 10
      // has one work entry plus a rest entry.
      expect(coverage.busiestHour, 9);
      expect(coverage.busiestHourEntries, 2);
      expect(coverage.peakHourReady, isFalse);
    });

    test('a peak hour needs three work entries on two days', () {
      final entries = [
        _entry(now, hour: 9),
        _entry(now, hour: 9),
        _entry(now.subtract(const Duration(days: 1)), hour: 9),
      ];
      final coverage = SignalCoverage.from(
        entries: entries,
        healthLogs: const [],
        now: now,
      );
      expect(coverage.busiestHourEntries, 3);
      expect(coverage.busiestHourDays, 2);
      expect(coverage.peakHourReady, isTrue);
    });

    test('entries outside the window are not counted', () {
      final entries = [_entry(now.subtract(const Duration(days: 40)))];
      final coverage = SignalCoverage.from(
        entries: entries,
        healthLogs: const [],
        now: now,
      );
      expect(coverage.loggedDays, 0);
      expect(coverage.workStudyEntries, 0);
    });
  });

  group('sleep and focus', () {
    test('no sleep logs gives a collecting state, never 3.4 vs 2.2', () {
      final entries = [_entry(now), _entry(now.subtract(const Duration(days: 1)))];
      final analysis = HealthCoachService.analyzeSleepFocus(
        healthLogs: const [],
        entries: entries,
        now: now,
      );
      expect(analysis.isCollecting, isTrue);
      expect(analysis.report, isNull);
      expect(analysis.goodDays, 0);
      expect(analysis.collectingMessage, contains('5'));
    });

    test('five days per bucket over two weeks produces an absolute difference',
        () {
      final entries = <JournalEntry>[];
      final logs = <HealthLog>[];
      // 5 well-slept days at focus 4, 5 short-slept days at focus 2, spanning
      // more than the 14-day minimum.
      for (var i = 0; i < 5; i++) {
        final good = now.subtract(Duration(days: i * 4));
        entries.add(_entry(good, mood: '🔥'));
        logs.add(_sleep(good, 8));
        final low = now.subtract(Duration(days: i * 4 + 1));
        entries.add(_entry(low, mood: '😐'));
        logs.add(_sleep(low, 5));
      }
      final analysis = HealthCoachService.analyzeSleepFocus(
        healthLogs: logs,
        entries: entries,
        now: now,
      );
      expect(analysis.isCollecting, isFalse);
      final report = analysis.report!;
      expect(report.goodDays, 5);
      expect(report.lowDays, 5);
      expect(report.focusDiff, closeTo(2.0, 0.001));
      // No percentage claim on an ordinal scale.
      expect(report.insight.contains('%'), isFalse);
      expect(report.insight, contains('فرق'));
    });
  });

  group('local coach answers', () {
    test('a single entry never becomes a peak hour', () {
      final answer = HealthCoachService.answerLocally(
        question: 'متى أفضل وقت أذاكر؟',
        entries: [_entry(now, hour: 8)],
        goals: const [],
        healthLogs: const [],
        now: now,
      );
      expect(answer, contains('مش عارفين وقت ذروتك'));
      expect(answer.contains('أعلى ذروة'), isFalse);
    });

    test('no sleep logs never prints a 0.0 average', () {
      final answer = HealthCoachService.answerLocally(
        question: 'إيه تأثير النوم على تركيزي؟',
        entries: const [],
        goals: const [],
        healthLogs: const [],
        now: now,
      );
      expect(answer.contains('0.0'), isFalse);
      expect(answer, contains('لسه مسجّلتش'));
    });
  });

  group('burnout index', () {
    test('an empty account gets a collecting state, not a score of 10', () {
      final analysis = AiAutoPilotService.analyzeBurnout(const [], now: now);
      expect(analysis.isCollecting, isTrue);
      expect(analysis.report, isNull);
      expect(analysis.collectingMessage, contains('10'));
      expect(analysis.collectingMessage, contains('5'));
    });

    test('the full minimum produces an index without invented components', () {
      final entries = <JournalEntry>[];
      final logs = <HealthLog>[];
      // 10 days with work hours; 3 of them with two consecutive hours; 5 sleep
      // logs inside the window.
      for (var i = 0; i < 10; i++) {
        final day = now.subtract(Duration(days: i));
        entries.add(_entry(day, hour: 9, mood: '😐'));
        if (i < 3) entries.add(_entry(day, hour: 10, mood: '😴'));
        if (i < 5) logs.add(_sleep(day, 6));
      }
      final analysis = AiAutoPilotService.analyzeBurnout(
        entries,
        healthLogs: logs,
        now: now,
      );
      expect(analysis.isCollecting, isFalse);
      final report = analysis.report!;
      expect(report.riskScore, inInclusiveRange(0, 100));
      expect(report.avgSleepHours, isNotNull);
      expect(report.fatigueDropPercent, isNotNull);
      expect(report.restHours, 0);
    });

    test('missing rest data is not a penalty', () {
      final entries = <JournalEntry>[];
      for (var i = 0; i < 10; i++) {
        final day = now.subtract(Duration(days: i));
        entries.add(_entry(day, hour: 9, mood: '😐'));
        if (i < 3) entries.add(_entry(day, hour: 10, mood: '😴'));
      }
      final logs = [
        for (var i = 0; i < 5; i++) _sleep(now.subtract(Duration(days: i)), 6),
      ];
      final withoutRest = AiAutoPilotService.analyzeBurnout(
        entries,
        healthLogs: logs,
        now: now,
      ).report!;

      final withRest = AiAutoPilotService.analyzeBurnout(
        [
          ...entries,
          _entry(now, hour: 20, category: 'راحة', mood: '😊'),
        ],
        healthLogs: logs,
        now: now,
      ).report!;

      // One logged rest hour only ever lowers the index; its absence added
      // nothing (the old code subtracted -8 for no rest data).
      expect(withRest.restHours, 1);
      expect(withRest.riskScore, lessThanOrEqualTo(withoutRest.riskScore));
    });
  });

  group('goals', () {
    test('a goal never worked on has no stale day count', () {
      final goal = Goal(
        id: 'g1',
        title: 'هدف جديد',
        category: 'عمل',
        targetHours: 10,
        loggedHours: 0,
      );
      expect(goal.staleDays, isNull);
      expect(goal.isStale, isFalse);
    });
  });
}
