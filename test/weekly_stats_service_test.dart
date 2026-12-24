import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/weekly_stats_service.dart';

JournalEntry _entry(
  DateTime day, {
  String category = 'عمل',
  String mood = '🔥',
  int hour = 9,
}) =>
    JournalEntry(
      id: 'e_${day.millisecondsSinceEpoch}_${mood}_$hour',
      date: formatDateKey(day),
      hour: hour,
      text: 'x',
      category: category,
      mood: mood,
    );

void main() {
  final now = DateTime(2026, 1, 20, 12);

  test('compare splits this week and last week', () {
    final entries = [
      // This week: 3 logged days, focus 4 + 3 + 4 = 3.67 avg, top عمل
      _entry(now, category: 'عمل', mood: '🔥'),
      _entry(now.subtract(const Duration(days: 2)), category: 'عمل', mood: '😊'),
      _entry(now.subtract(const Duration(days: 4)), category: 'عمل', mood: '🔥'),
      // Last week: 3 logged days, focus 1 + 2 + 1 = 1.33 avg, top دراسة
      _entry(now.subtract(const Duration(days: 7)), category: 'دراسة', mood: '😴'),
      _entry(now.subtract(const Duration(days: 8)), category: 'دراسة', mood: '😐'),
      _entry(now.subtract(const Duration(days: 9)), category: 'دراسة', mood: '😴'),
      // Too old: ignored
      _entry(now.subtract(const Duration(days: 20)), category: 'راحة', mood: '🔥'),
    ];
    final c = WeeklyStatsService.compare(entries, now: now);
    expect(c.thisWeek.hours, 3);
    expect(c.lastWeek.hours, 3);
    expect(c.thisWeek.loggedDays, 3);
    expect(c.lastWeek.loggedDays, 3);
    expect(c.isComparable, isTrue);
    expect(c.hoursDelta, 0);
    expect(c.thisWeek.avgFocus, closeTo(11 / 3, 0.001));
    expect(c.lastWeek.avgFocus, closeTo(4 / 3, 0.01));
    expect(c.focusDelta, greaterThan(0));
    expect(c.thisWeek.topCategory, 'عمل');
    expect(c.lastWeek.topCategory, 'دراسة');
  });

  test('empty weeks have no average and no delta, not zero', () {
    final c = WeeklyStatsService.compare(const [], now: now);
    expect(c.thisWeek.hours, 0);
    expect(c.lastWeek.hours, 0);
    // 0.0 used to be reported as a real average and then compared.
    expect(c.thisWeek.avgFocus, isNull);
    expect(c.thisWeek.topCategory, isNull);
    expect(c.isComparable, isFalse);
    expect(c.hoursDelta, isNull);
    expect(c.focusDelta, isNull);
    expect(c.collectingMessage, contains('3'));
  });

  test('two entries inside one slot are one hour, not two', () {
    final day = now;
    final entries = [
      _entry(day, hour: 9),
      _entry(day, hour: 9),
    ];
    final stats = WeeklyStatsService.computeStats(
      entries,
      start: DateTime(2026, 1, 14),
      endExclusive: DateTime(2026, 1, 21),
    );
    expect(stats.entries, 2);
    expect(stats.hours, 1);
    expect(stats.loggedDays, 1);
  });

  test('a tie for the top category has no winner', () {
    final entries = [
      _entry(now, category: 'عمل'),
      _entry(now.subtract(const Duration(days: 1)), category: 'دراسة'),
    ];
    final stats = WeeklyStatsService.computeStats(
      entries,
      start: DateTime(2026, 1, 14),
      endExclusive: DateTime(2026, 1, 21),
    );
    expect(stats.topCategory, isNull);
  });

  test('a week under three logged days is not comparable', () {
    final entries = [
      _entry(now, category: 'عمل'),
      _entry(now.subtract(const Duration(days: 1)), category: 'عمل'),
    ];
    final c = WeeklyStatsService.compare(entries, now: now);
    expect(c.thisWeek.loggedDays, 2);
    expect(c.isComparable, isFalse);
    expect(c.hoursDelta, isNull);
  });
}
