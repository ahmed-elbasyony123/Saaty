import '../models/app_models.dart';

/// When a repeating subtask comes round again (#102).
///
/// Pure date arithmetic on local date keys: no clock, no timers, no background
/// service. The app resolves recurrence when it reads its goals, which is the
/// same doctrine the reminder scheduler states — a slot is a wall-clock instant
/// on a date, not an elapsed interval — so a machine that was asleep for three
/// weeks cannot shift anything, and a user who did not open the app for three
/// weeks sees one open subtask rather than three.
///
/// Dates are built from year/month/day components and normalised by `DateTime`,
/// so a day across a DST change is still one calendar day.
class RecurrenceService {
  const RecurrenceService._();

  /// The first date this [rule] comes round again, strictly after
  /// [fromDateKey].
  ///
  /// Null when the rule cannot produce a date at all (a weekly rule with no
  /// weekday, an unreadable date). Callers treat null as "nothing is due"
  /// rather than falling back to a default period.
  static String? nextDue(RecurrenceRule rule, String fromDateKey) {
    final from = _parseDateKey(fromDateKey);
    if (from == null || !rule.isValid) return null;
    switch (rule.kind) {
      case RecurrenceKind.daily:
        return formatDateKey(DateTime(from.year, from.month, from.day + 1));
      case RecurrenceKind.everyNDays:
        final n = rule.intervalDays.clamp(1, 365);
        return formatDateKey(DateTime(from.year, from.month, from.day + n));
      case RecurrenceKind.weekly:
        final days = rule.weekdays.toSet();
        // Seven steps is every weekday once: if none of them is chosen the
        // rule is not a rule, and the loop falling through says so.
        for (var i = 1; i <= 7; i++) {
          final candidate = DateTime(from.year, from.month, from.day + i);
          if (days.contains(candidate.weekday)) {
            return formatDateKey(candidate);
          }
        }
        return null;
      case RecurrenceKind.monthly:
        final day = rule.dayOfMonth.clamp(1, 31);
        final thisMonth = _clampedDay(from.year, from.month, day);
        if (thisMonth.isAfter(from)) return formatDateKey(thisMonth);
        final nextMonth = DateTime(from.year, from.month + 1, 1);
        return formatDateKey(_clampedDay(nextMonth.year, nextMonth.month, day));
      case RecurrenceKind.everyNMonths:
        // A month interval is not 30 days: the day of the month has to survive
        // the step, and a month too short for it clamps to its last day (the
        // 31st into February is the 28th, or the 29th in a leap year).
        final months = rule.intervalMonths.clamp(1, 120);
        final target = DateTime(from.year, from.month + months, 1);
        return formatDateKey(_clampedDay(target.year, target.month, from.day));
    }
  }

  /// Whether a repeating subtask completed on [completedAt] is due again on
  /// [todayKey].
  ///
  /// Never completed means already open, so nothing is due: the subtask is
  /// waiting for the user, not for the calendar.
  static bool isDue(
    RecurrenceRule rule,
    String? completedAt,
    String todayKey,
  ) {
    final last = dateKeyOrNull(completedAt);
    if (last == null) return false;
    final due = nextDue(rule, last);
    if (due == null) return false;
    // Date keys are yyyy-MM-dd, so lexical order is calendar order.
    return due.compareTo(todayKey) <= 0;
  }

  /// The rule in words, for the subtask row and the picker.
  static String label(RecurrenceRule rule) {
    switch (rule.kind) {
      case RecurrenceKind.daily:
        return 'كل يوم';
      case RecurrenceKind.everyNDays:
        if (rule.intervalDays <= 1) return 'كل يوم';
        if (rule.intervalDays == 2) return 'كل يومين';
        return 'كل ${rule.intervalDays} أيام';
      case RecurrenceKind.weekly:
        final names = [
          for (final d in rule.weekdays)
            if (d >= 1 && d <= 7) kArabicWeekdayNames[d - 1],
        ];
        if (names.isEmpty) return 'أسبوعي';
        return 'كل ${names.join(' و')}';
      case RecurrenceKind.monthly:
        return 'كل شهر يوم ${rule.dayOfMonth}';
      case RecurrenceKind.everyNMonths:
        return _monthsLabel(rule.intervalMonths);
    }
  }

  /// «كل شهرين» for two, «كل N شهور» for anything else.
  static String _monthsLabel(int months) {
    if (months <= 1) return 'كل شهر';
    if (months == 2) return 'كل شهرين';
    return 'كل $months شهور';
  }

  /// A short form for the chip on a dense row.
  static String shortLabel(RecurrenceRule rule) {
    switch (rule.kind) {
      case RecurrenceKind.daily:
        return 'يومي';
      case RecurrenceKind.everyNDays:
        return rule.intervalDays <= 1 ? 'يومي' : 'كل ${rule.intervalDays} يوم';
      case RecurrenceKind.weekly:
        if (rule.weekdays.length == 1) {
          final d = rule.weekdays.first;
          if (d >= 1 && d <= 7) return 'كل ${kArabicWeekdayNames[d - 1]}';
        }
        return 'أسبوعي';
      case RecurrenceKind.monthly:
        return 'شهري ${rule.dayOfMonth}';
      case RecurrenceKind.everyNMonths:
        return _monthsLabel(rule.intervalMonths);
    }
  }

  static DateTime? _parseDateKey(String? key) {
    final raw = dateKeyOrNull(key);
    if (raw == null) return null;
    final parts = raw.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final date = DateTime(y, m, d);
    // DateTime normalises 31 February into March; a key that does not survive
    // the round trip was never a real date.
    if (date.year != y || date.month != m || date.day != d) return null;
    return date;
  }

  /// The last day of the month [month] of [year].
  static int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  /// [day] of that month, pulled back to the month's last day when the month is
  /// shorter.
  ///
  /// A monthly rule on the 31st must not skip February: clamping keeps a habit
  /// alive, while skipping would quietly make a monthly subtask bimonthly.
  static DateTime _clampedDay(int year, int month, int day) {
    final last = daysInMonth(year, month);
    return DateTime(year, month, day < 1 ? 1 : (day > last ? last : day));
  }
}
