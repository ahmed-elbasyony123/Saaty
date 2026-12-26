/// Calendar-day arithmetic on `YYYY-MM-DD` keys.
///
/// Every day count in the app counts calendar days, not elapsed hours. Two
/// things follow from that, and both are why this file works on UTC midnights
/// built from the key rather than on local `DateTime`s:
///
/// * `DateTime.difference` on two local midnights returns 23 or 25 hours across
///   a DST change, so `inDays` can turn one day into zero. Egypt observes DST,
///   so that is a real defect and not a theoretical one.
/// * A date must not flip to "passed" at 00:01 on the day itself: the day is
///   still today until the local calendar moves on.
///
/// The goal-deadline reminder and the countdown share these helpers so both
/// answer the same question the same way.
library;

final RegExp _dateKeyPattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// The UTC midnight a `YYYY-MM-DD` key names, or null when the key is
/// malformed or names a day that does not exist (`2026-02-30`, `2027-02-29`).
DateTime? dateKeyToUtc(String? key) {
  if (key == null) return null;
  final match = _dateKeyPattern.firstMatch(key.trim());
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final utc = DateTime.utc(year, month, day);
  // 2026-02-30 parses to March 2nd, so the round trip is the validity check.
  if (utc.year != year || utc.month != month || utc.day != day) return null;
  return utc;
}

/// The `YYYY-MM-DD` key of the local calendar day [at] falls on.
String dateKeyOfLocalDay(DateTime at) {
  final year = at.year.toString().padLeft(4, '0');
  final month = at.month.toString().padLeft(2, '0');
  final day = at.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Calendar days from [fromKey] to [toKey]; null when either key is unreadable.
///
/// Both sides are UTC midnights, so the difference is always a whole number of
/// 24-hour days and a DST change cannot shorten or lengthen one.
int? daysBetweenDateKeys(String? fromKey, String? toKey) {
  final from = dateKeyToUtc(fromKey);
  final to = dateKeyToUtc(toKey);
  if (from == null || to == null) return null;
  return to.difference(from).inDays;
}

/// Calendar days from today (the local calendar day of [now]) to [dateKey].
///
/// 0 on the day itself, positive while it is still ahead, negative once it has
/// passed. Null when the key is unreadable.
int? daysUntilDateKey(String? dateKey, {DateTime? now}) {
  final today = dateKeyOfLocalDay(now ?? DateTime.now());
  return daysBetweenDateKeys(today, dateKey);
}

/// The local calendar midnight a `YYYY-MM-DD` key names, or null when the key
/// is malformed or names a day that does not exist.
DateTime? dateKeyToLocalMidnight(String? key) {
  final utc = dateKeyToUtc(key);
  if (utc == null) return null;
  return DateTime(utc.year, utc.month, utc.day);
}

/// Adds [days] whole calendar days in local time without shifting across DST
/// transitions (unlike `add(Duration(days: ...))`, which adds 24h elapsed).
DateTime addLocalDays(DateTime dt, int days) =>
    DateTime(dt.year, dt.month, dt.day + days);

/// The Monday local midnight of the week containing [at].
DateTime mondayOfLocalWeek(DateTime at) =>
    DateTime(at.year, at.month, at.day - (at.weekday - 1));

/// The `YYYY-MM-DD` key for the Monday starting [at]'s week.
String weekStartDateKey(DateTime at) =>
    dateKeyOfLocalDay(mondayOfLocalWeek(at));
