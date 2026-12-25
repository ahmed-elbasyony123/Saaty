import 'app_models.dart';

/// Minimum sample sizes per signal (root-cause audit for #48, section 6).
///
/// Every threshold here is the Tier 1 ("directional") minimum: below it a
/// signal has no number at all, only a collecting state that says what is
/// missing and how to fix it.
class SignalThresholds {
  SignalThresholds._();

  /// Rolling window every signal is computed over.
  static const int windowDays = 14;

  /// Sleep <-> focus: matched days needed in each bucket (>= 7 h and < 7 h).
  static const int sleepFocusDaysPerBucket = 5;

  /// Sleep <-> focus: the matched days must span at least this many days.
  static const int sleepFocusSpanDays = 14;

  /// Peak hour: work/study entries needed in the candidate hour.
  static const int peakHourEntries = 3;

  /// Peak hour: the candidate hour must appear on this many distinct days.
  static const int peakHourDistinctDays = 2;

  /// Burnout index: days with at least one work/study entry.
  static const int burnoutWorkDays = 10;

  /// Burnout index: days with at least two consecutive work/study hours.
  static const int burnoutConsecutiveDays = 3;

  /// Burnout index: sleep logs inside the window.
  static const int burnoutSleepDays = 5;

  /// Week vs week: logged days needed in each of the two weeks.
  static const int weekCompareDaysPerWeek = 3;

  /// Distraction radar: entries in the same hour.
  static const int distractionEntries = 3;

  /// Distraction radar: distinct days the worst hour must appear on.
  static const int distractionDistinctDays = 2;

  /// Category donut: entries before a distribution is shown at all.
  static const int categoryDonutEntries = 5;
}

/// Categories a focus signal may be built from. Rest and distraction hours
/// are not work, so they never become a "peak focus hour".
const Set<String> kFocusCategories = {'عمل', 'دراسة'};

/// The categories that mean "not work" for the fatigue curve.
const String kRestCategory = 'راحة';
const String kHealthCategory = 'صحة';
const String kDistractionCategory = 'تشتت';

/// One snapshot of what the user has actually logged, computed once per
/// screen so every card asks the same question instead of running its own
/// `isEmpty` check (audit 8.2.5).
class SignalCoverage {
  /// Length of the rolling window the counts cover.
  final int windowDays;

  /// Distinct dates with at least one journal entry.
  final int loggedDays;

  /// Work/study entries inside the window.
  final int workStudyEntries;

  /// Distinct dates carrying at least one work/study entry.
  final int workStudyDays;

  /// Days with at least two consecutive work/study hours.
  final int consecutiveRunDays;

  /// Distinct dates with a sleep log inside the window.
  final int sleepDays;

  /// Entries in the distraction category inside the window.
  final int distractionEntries;

  /// Distinct dates those distraction entries fall on.
  final int distractionDays;

  /// The hour with the most work/study entries, or null when there are none.
  final int? busiestHour;

  /// Work/study entries in [busiestHour].
  final int busiestHourEntries;

  /// Distinct dates those entries fall on.
  final int busiestHourDays;

  /// Live (non-deleted) entries the coverage was built from, before the
  /// window filter is applied.
  final int totalEntries;

  const SignalCoverage({
    required this.windowDays,
    required this.loggedDays,
    required this.workStudyEntries,
    required this.workStudyDays,
    required this.consecutiveRunDays,
    required this.sleepDays,
    required this.distractionEntries,
    required this.distractionDays,
    this.busiestHour,
    this.busiestHourEntries = 0,
    this.busiestHourDays = 0,
    this.totalEntries = 0,
  });

  static const SignalCoverage empty = SignalCoverage(
    windowDays: SignalThresholds.windowDays,
    loggedDays: 0,
    workStudyEntries: 0,
    workStudyDays: 0,
    consecutiveRunDays: 0,
    sleepDays: 0,
    distractionEntries: 0,
    distractionDays: 0,
    totalEntries: 0,
  );

  /// Whether a peak-hour claim may be made.
  bool get peakHourReady =>
      busiestHourEntries >= SignalThresholds.peakHourEntries &&
      busiestHourDays >= SignalThresholds.peakHourDistinctDays;

  /// Whether the burnout index may be computed at all. Each component of the
  /// composite needs its own minimum, and the weakest one gates the card.
  bool get burnoutReady =>
      workStudyDays >= SignalThresholds.burnoutWorkDays &&
      consecutiveRunDays >= SignalThresholds.burnoutConsecutiveDays &&
      sleepDays >= SignalThresholds.burnoutSleepDays;

  /// Whether the distraction radar may name a worst hour.
  bool get distractionReady =>
      distractionEntries >= SignalThresholds.distractionEntries &&
      distractionDays >= SignalThresholds.distractionDistinctDays;

  /// Whether the category donut may show a distribution. Counted over the
  /// entries the card is given, not over the 14-day window.
  bool get categoryDonutReady =>
      totalEntries >= SignalThresholds.categoryDonutEntries;

  /// Builds the snapshot from everything the screens already hold.
  ///
  /// [now] exists so tests can pin the window.
  factory SignalCoverage.from({
    required List<JournalEntry> entries,
    required List<HealthLog> healthLogs,
    DateTime? now,
    int windowDays = SignalThresholds.windowDays,
  }) {
    final today = now ?? DateTime.now();
    final startDay = DateTime(today.year, today.month, today.day)
        .subtract(Duration(days: windowDays - 1));

    bool inWindow(String date) {
      final dt = DateTime.tryParse(date);
      if (dt == null) return false;
      return !dt.isBefore(startDay);
    }

    final live = entries.where((e) => !e.isDeleted).toList();
    final windowEntries = live.where((e) => inWindow(e.date)).toList();

    final loggedDates = <String>{};
    final workDates = <String>{};
    final distractionDates = <String>{};
    final hoursByDate = <String, Set<int>>{};
    final hourCounts = <int, int>{};
    final hourDates = <int, Set<String>>{};
    var workEntries = 0;
    var distractionEntries = 0;

    for (final e in windowEntries) {
      loggedDates.add(e.date);
      final isWork = kFocusCategories.contains(e.category);
      if (isWork) {
        workEntries++;
        workDates.add(e.date);
        hoursByDate.putIfAbsent(e.date, () => <int>{}).add(e.hour);
        hourCounts[e.hour] = (hourCounts[e.hour] ?? 0) + 1;
        hourDates.putIfAbsent(e.hour, () => <String>{}).add(e.date);
      }
      if (e.category == kDistractionCategory) {
        distractionEntries++;
        distractionDates.add(e.date);
      }
    }

    var consecutiveDays = 0;
    for (final hours in hoursByDate.values) {
      final sorted = hours.toList()..sort();
      for (var i = 1; i < sorted.length; i++) {
        if (sorted[i] == sorted[i - 1] + 1) {
          consecutiveDays++;
          break;
        }
      }
    }

    int? busiestHour;
    var busiestCount = 0;
    // Deterministic: the earliest hour wins a tie.
    final hours = hourCounts.keys.toList()..sort();
    for (final h in hours) {
      final count = hourCounts[h]!;
      if (count > busiestCount) {
        busiestCount = count;
        busiestHour = h;
      }
    }

    final sleepDates = <String>{};
    for (final h in healthLogs) {
      if (h.sleepHours != null && inWindow(h.date)) sleepDates.add(h.date);
    }

    return SignalCoverage(
      windowDays: windowDays,
      loggedDays: loggedDates.length,
      workStudyEntries: workEntries,
      workStudyDays: workDates.length,
      consecutiveRunDays: consecutiveDays,
      sleepDays: sleepDates.length,
      distractionEntries: distractionEntries,
      distractionDays: distractionDates.length,
      busiestHour: busiestHour,
      busiestHourEntries: busiestHour == null ? 0 : hourCounts[busiestHour]!,
      busiestHourDays: busiestHour == null ? 0 : hourDates[busiestHour]!.length,
      totalEntries: live.length,
    );
  }
}
