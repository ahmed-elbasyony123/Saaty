import '../models/app_models.dart';
import '../models/signal_coverage.dart';

/// What one week of journal data actually contains.
///
/// [hours] counts distinct (date, hour) slots, not entries: two entries inside
/// one slot are one hour of the day, and the old code reported them as two.
/// [avgFocus] is null when the week has no entries, so an empty week can never
/// become a 0.0 baseline for a delta.
class WeekStats {
  final int hours;
  final int loggedDays;
  final int entries;
  final double? avgFocus;
  final String? topCategory;

  const WeekStats({
    required this.hours,
    required this.loggedDays,
    required this.entries,
    this.avgFocus,
    this.topCategory,
  });

  static const WeekStats empty = WeekStats(
    hours: 0,
    loggedDays: 0,
    entries: 0,
  );

  bool get hasData => entries > 0;
}

class WeekCompare {
  final WeekStats thisWeek;
  final WeekStats lastWeek;

  const WeekCompare({required this.thisWeek, required this.lastWeek});

  /// Both weeks need [SignalThresholds.weekCompareDaysPerWeek] logged days
  /// before a delta means anything.
  bool get isComparable =>
      thisWeek.loggedDays >= SignalThresholds.weekCompareDaysPerWeek &&
      lastWeek.loggedDays >= SignalThresholds.weekCompareDaysPerWeek;

  int? get hoursDelta => isComparable ? thisWeek.hours - lastWeek.hours : null;

  double? get focusDelta {
    if (!isComparable) return null;
    final a = thisWeek.avgFocus;
    final b = lastWeek.avgFocus;
    if (a == null || b == null) return null;
    return a - b;
  }

  /// The honest "collecting data" state (audit section 7).
  String get collectingMessage =>
      'مفيش بيانات كفاية للمقارنة. محتاجين ${SignalThresholds.weekCompareDaysPerWeek} أيام مسجّلة في الأسبوع ده و${SignalThresholds.weekCompareDaysPerWeek} في اللي فات.\n'
      'عندك: ${thisWeek.loggedDays} و${lastWeek.loggedDays}.';
}

/// Compares the last 7 days with the 7 days before them.
class WeeklyStatsService {
  static WeekStats computeStats(
    List<JournalEntry> entries, {
    required DateTime start,
    required DateTime endExclusive,
  }) {
    final inRange = entries.where((e) {
      if (e.isDeleted) return false;
      final dt = DateTime.tryParse(e.date);
      if (dt == null) return false;
      return !dt.isBefore(start) && dt.isBefore(endExclusive);
    }).toList();
    if (inRange.isEmpty) {
      return WeekStats.empty;
    }

    final slots = <String>{};
    final days = <String>{};
    final counts = <String, int>{};
    final focusScores = inRange.map((e) => e.focusScore).whereType<int>().toList();
    final totalFocus = focusScores.fold<int>(0, (sum, v) => sum + v);
    for (final e in inRange) {
      slots.add('${e.date}#${e.hour}');
      days.add(e.date);
      counts[e.category] = (counts[e.category] ?? 0) + 1;
    }

    // Deterministic: alphabetical on a tie, and no winner at all when the top
    // two categories are equal (map insertion order is not a tie-break).
    final sorted = counts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    String? top;
    if (sorted.isNotEmpty) {
      final tied = sorted.length > 1 && sorted[1].value == sorted[0].value;
      top = tied ? null : sorted.first.key;
    }

    return WeekStats(
      hours: slots.length,
      loggedDays: days.length,
      entries: inRange.length,
      // Averaged over the entries that carry a mood, not over all of them:
      // an entry without one is not a zero.
      avgFocus: focusScores.isEmpty ? null : totalFocus / focusScores.length,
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
