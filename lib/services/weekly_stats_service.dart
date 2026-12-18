import '../models/app_models.dart';

class WeekStats {
  final int hours;
  final double avgFocus;
  final String? topCategory;

  const WeekStats({
    required this.hours,
    required this.avgFocus,
    this.topCategory,
  });
}

class WeekCompare {
  final WeekStats thisWeek;
  final WeekStats lastWeek;

  const WeekCompare({required this.thisWeek, required this.lastWeek});

  int get hoursDelta => thisWeek.hours - lastWeek.hours;
  double get focusDelta => thisWeek.avgFocus - lastWeek.avgFocus;
}

/// Compares the last 7 days with the 7 days before them.
class WeeklyStatsService {
  static WeekStats computeStats(
    List<JournalEntry> entries, {
    required DateTime start,
    required DateTime endExclusive,
  }) {
    final inRange = entries.where((e) {
      final dt = DateTime.tryParse(e.date);
      if (dt == null) return false;
      return !dt.isBefore(start) && dt.isBefore(endExclusive);
    }).toList();
    if (inRange.isEmpty) {
      return const WeekStats(hours: 0, avgFocus: 0);
    }
    final totalFocus =
        inRange.fold<int>(0, (sum, e) => sum + e.focusScore);
    final counts = <String, int>{};
    for (final e in inRange) {
      counts[e.category] = (counts[e.category] ?? 0) + 1;
    }
    String? top;
    int topCount = 0;
    counts.forEach((cat, count) {
      if (count > topCount) {
        topCount = count;
        top = cat;
      }
    });
    return WeekStats(
      hours: inRange.length,
      avgFocus: totalFocus / inRange.length,
      topCategory: top,
    );
  }

  static WeekCompare compare(List<JournalEntry> entries, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final startToday = DateTime(today.year, today.month, today.day);
    final thisStart = startToday.subtract(const Duration(days: 6));
    final thisEnd = startToday.add(const Duration(days: 1));
    final lastStart = thisStart.subtract(const Duration(days: 7));
    final lastEnd = thisStart;
    return WeekCompare(
      thisWeek: computeStats(entries, start: thisStart, endExclusive: thisEnd),
      lastWeek: computeStats(entries, start: lastStart, endExclusive: lastEnd),
    );
  }
}
