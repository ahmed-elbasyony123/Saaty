import 'app_models.dart';

/// Spaced repetition for goals (#175): a lecture comes back on a schedule the
/// user sets, not on fixed numbers.
///
/// The schedule is a list of gaps in days — 3 / 7 / 21, or 3 / 5 / 12 / 20 —
/// measured from the previous review. A goal walks the list once; after the
/// last gap it is done. Everything here is pure so the arithmetic is testable
/// without a database, a clock or a screen.
class ReviewSchedule {
  const ReviewSchedule({
    required this.intervals,
    required this.stage,
    required this.lastReviewedAt,
  });

  /// The gaps between reviews, in days, in the order they are taken.
  final List<int> intervals;

  /// How many reviews are already done. `0` means the next one is the first.
  final int stage;

  /// The anchor the current gap is measured from: when the goal was created
  /// before the first review, and when the last review happened after it.
  final DateTime? lastReviewedAt;

  /// True once every interval has been used: the goal is finished reviewing.
  bool get isComplete => stage >= intervals.length;

  /// The gap this goal is currently waiting out, or null when it is complete.
  int? get currentInterval => isComplete ? null : intervals[stage];

  /// When the next review falls due, or null when the goal is complete or has
  /// no anchor to measure from.
  ///
  /// The first gap is measured from the day the goal was created, so a lecture
  /// added today comes back after the first interval, not immediately.
  DateTime? get nextDueAt {
    if (isComplete) return null;
    final last = lastReviewedAt;
    if (last == null) return null;
    return DateTime(last.year, last.month, last.day)
        .add(Duration(days: currentInterval!));
  }

  /// Whether a review is waiting to be done at [now].
  bool isDue(DateTime now) {
    if (isComplete) return false;
    final due = nextDueAt;
    if (due == null) return false;
    return !now.isBefore(due);
  }

  /// How many whole days late the review is; 0 when it is not late.
  ///
  /// A missed review stays due and keeps its stage — it is never skipped ahead
  /// or dropped, because a lecture that was not revised is exactly the one that
  /// needs revising.
  int daysOverdue(DateTime now) {
    final due = nextDueAt;
    if (due == null || isComplete) return 0;
    if (now.isBefore(due)) return 0;
    return DateTime(now.year, now.month, now.day)
        .difference(due)
        .inDays;
  }

  /// The schedule after the review at [completedAt].
  ReviewSchedule advance(DateTime completedAt) {
    if (isComplete) return this;
    return ReviewSchedule(
      intervals: intervals,
      stage: stage + 1,
      lastReviewedAt: completedAt,
    );
  }

  /// The schedule a goal starts with, anchored on the day it was created.
  factory ReviewSchedule.initial(
    List<int> intervals, {
    required DateTime startedAt,
  }) =>
      ReviewSchedule(
        intervals: normalizeReviewIntervals(intervals),
        stage: 0,
        lastReviewedAt: startedAt,
      );
}

/// What a goal falls back to when the user has not set anything.
const List<int> defaultReviewIntervals = <int>[3, 7, 21];

/// The most gaps a schedule may carry, so a typo cannot schedule a review
/// years out.
const int maxReviewIntervals = 12;

/// Cleans a user-entered list of gaps.
///
/// Zero, negative and absurd values are dropped rather than rejected: a half
/// typed list should still schedule something sensible. An empty result falls
/// back to [defaultReviewIntervals] so a goal is never left with no schedule.
List<int> normalizeReviewIntervals(Iterable<int> raw) {
  final cleaned = <int>{
    for (final days in raw)
      if (days > 0 && days <= 3650) days,
  }.toList()
    ..sort();
  if (cleaned.isEmpty) return List<int>.of(defaultReviewIntervals);
  if (cleaned.length > maxReviewIntervals) {
    return cleaned.sublist(0, maxReviewIntervals);
  }
  return cleaned;
}

/// The goals whose review is due at [now], soonest first.
///
/// This is the only thing that decides which lecture comes back today: the
/// home screen and the task list both read it, so they cannot disagree.
List<Goal> goalsDueForReview(List<Goal> goals, DateTime now) => <Goal>[
      for (final goal in goals)
        if (!goal.isDeleted && goal.reviewDueOn(now)) goal,
    ]..sort((a, b) {
        final aDue = a.nextReviewDate;
        final bDue = b.nextReviewDate;
        if (aDue == null && bDue == null) return 0;
        if (aDue == null) return -1;
        if (bDue == null) return 1;
        return aDue.compareTo(bDue);
      });

/// The goal as it stands after its review was done on [completedAt].
///
/// The stage moves on and the day of this review anchors the next gap. A goal
/// that has finished every gap keeps its last stage and stops being due.
Goal advanceReview(Goal goal, DateTime completedAt) {
  final schedule = goal.reviewSchedule.advance(completedAt);
  return goal.copyWith(
    reviewStage: schedule.stage,
    lastReviewedDate: _dateKey(completedAt),
    updatedAt: DateTime.now().millisecondsSinceEpoch,
  );
}

String _dateKey(DateTime at) =>
    '${at.year.toString().padLeft(4, '0')}-'
    '${at.month.toString().padLeft(2, '0')}-'
    '${at.day.toString().padLeft(2, '0')}';
