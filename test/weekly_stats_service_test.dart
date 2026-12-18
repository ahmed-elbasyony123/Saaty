import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/weekly_stats_service.dart';

JournalEntry _entry(DateTime day, {String category = 'عمل', String mood = '🔥'}) =>
    JournalEntry(
      id: 'e_${day.millisecondsSinceEpoch}_$mood',
      date: formatDateKey(day),
      hour: 9,
      text: 'x',
      category: category,
      mood: mood,
    );

void main() {
  final now = DateTime(2026, 1, 20, 12);

  test('compare splits this week and last week', () {
    final entries = [
      // This week: 2 entries, focus 4 + 3 = 3.5 avg, top عمل
      _entry(now, category: 'عمل', mood: '🔥'),
      _entry(now.subtract(const Duration(days: 2)), category: 'عمل', mood: '😊'),
      // Last week: 3 entries, focus 1 + 2 + 1 = 1.33 avg, top دراسة
      _entry(now.subtract(const Duration(days: 7)), category: 'دراسة', mood: '😴'),
      _entry(now.subtract(const Duration(days: 8)), category: 'دراسة', mood: '😐'),
      _entry(now.subtract(const Duration(days: 9)), category: 'دراسة', mood: '😴'),
      // Too old: ignored
      _entry(now.subtract(const Duration(days: 20)), category: 'راحة', mood: '🔥'),
    ];
    final c = WeeklyStatsService.compare(entries, now: now);
    expect(c.thisWeek.hours, 2);
    expect(c.lastWeek.hours, 3);
    expect(c.hoursDelta, -1);
    expect(c.thisWeek.avgFocus, closeTo(3.5, 0.001));
    expect(c.lastWeek.avgFocus, closeTo(4 / 3, 0.01));
    expect(c.focusDelta, greaterThan(0));
    expect(c.thisWeek.topCategory, 'عمل');
    expect(c.lastWeek.topCategory, 'دراسة');
  });

  test('empty weeks give zero stats', () {
    final c = WeeklyStatsService.compare(const [], now: now);
    expect(c.thisWeek.hours, 0);
    expect(c.lastWeek.hours, 0);
    expect(c.thisWeek.avgFocus, 0);
    expect(c.thisWeek.topCategory, isNull);
    expect(c.hoursDelta, 0);
  });
}
