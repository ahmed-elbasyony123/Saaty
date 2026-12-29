import 'dart:convert';

import 'date_keys.dart';
import 'review_schedule.dart';

/// A number and its Arabic unit, kept together (#170).
///
/// The pair is wrapped in a Unicode isolate and joined with a no-break space, so
/// a line can never break between "76" and "د" and the digits keep a stable
/// order next to a date, a Latin code or a percentage. An isolate on its own
/// fixes direction only; the no-break space is what stops the break.
String countWithUnit(Object count, String unit) =>
    '\u2068$count\u00A0$unit\u2069';

String formatDurationMinutesArabic(int totalMinutes) {
  final safe = totalMinutes < 0 ? 0 : totalMinutes;
  final h = safe ~/ 60;
  final m = safe % 60;
  if (h == 0) return countWithUnit(m, 'د');
  if (m == 0) return countWithUnit(h, 'س');
  return '${countWithUnit(h, 'س')} ${countWithUnit(m, 'د')}';
}

class JournalEntry {
  final String id;
  final String date; // YYYY-MM-DD
  final int hour; // 0..23
  final String text;
  final String category;

  /// Stable identifier for the calendar day and hour this entry occupies.
  String get slotKey => '$date#$hour';

  /// How the user felt, when they said. Optional on purpose: collecting data
  /// is our concern, not something to force on them, so an entry with no mood
  /// is complete and simply contributes nothing to the focus figures.
  final String? mood;

  /// How this entry was written: [sourceUser] or [sourceAi]. The app writes
  /// its own notes (a streak repair, for instance) as [sourceAi] so nothing
  /// later mistakes them for something the user logged.
  final String source;

  /// When the work actually happened, when the app knew it. The slot start is
  /// a clamped UI position, not a measurement of the user's day.
  final int? observedAt;

  final String? goalId;
  final bool syncedToCalendar;
  final String? calendarEventId;
  final int updatedAt;
  final int? deletedAt;

  static const String sourceUser = 'user';
  static const String sourceAi = 'ai';

  JournalEntry({
    required this.id,
    required this.date,
    required this.hour,
    required this.text,
    required this.category,
    this.mood,
    this.source = sourceUser,
    this.observedAt,
    this.goalId,
    this.syncedToCalendar = false,
    this.calendarEventId,
    int? updatedAt,
    this.deletedAt,
  }) : updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  bool get isDeleted => deletedAt != null;

  /// The 1..4 score the mood stands for, or null when there is no mood.
  ///
  /// Null is not zero: a missing mood must drop out of an average rather than
  /// be counted as a mediocre day, and an emoji we do not recognise scores
  /// nothing instead of being assumed average.
  int? get focusScore {
    switch (mood) {
      case '🔥':
        return 4;
      case '😊':
        return 3;
      case '😐':
        return 2;
      case '😴':
        return 1;
      default:
        return null;
    }
  }

  JournalEntry copyWith({
    String? id,
    String? date,
    int? hour,
    String? text,
    String? category,
    String? mood,
    String? source,
    int? observedAt,
    String? goalId,
    bool? syncedToCalendar,
    String? calendarEventId,
    int? updatedAt,
    int? deletedAt,
  }) {
    return JournalEntry(
      id: id ?? this.id,
      date: date ?? this.date,
      hour: hour ?? this.hour,
      text: text ?? this.text,
      category: category ?? this.category,
      mood: mood ?? this.mood,
      source: source ?? this.source,
      observedAt: observedAt ?? this.observedAt,
      goalId: goalId ?? this.goalId,
      syncedToCalendar: syncedToCalendar ?? this.syncedToCalendar,
      calendarEventId: calendarEventId ?? this.calendarEventId,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'date': date,
        'hour': hour,
        'text': text,
        'category': category,
        'mood': mood,
        'source': source,
        'observed_at': observedAt,
        'goal_id': goalId,
        'synced_to_calendar': syncedToCalendar ? 1 : 0,
        'calendar_event_id': calendarEventId,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };

  factory JournalEntry.fromDbMap(Map<String, dynamic> map) => JournalEntry(
        id: map['id'] as String,
        date: map['date'] as String,
        hour: (map['hour'] as num).toInt(),
        text: map['text'] as String,
        category: map['category'] as String? ?? 'عمل',
        mood: map['mood'] as String?,
        source: map['source'] as String? ?? JournalEntry.sourceUser,
        observedAt: (map['observed_at'] as num?)?.toInt(),
        goalId: map['goal_id'] as String?,
        syncedToCalendar: (map['synced_to_calendar'] as num? ?? 0) == 1,
        calendarEventId: map['calendar_event_id'] as String?,
        updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
        deletedAt: (map['deleted_at'] as num?)?.toInt(),
      );

  Map<String, dynamic> toCloudJson() => {
        'id': id,
        'date': date,
        'hour': hour,
        'text': text,
        'category': category,
        'mood': mood,
        'goal_id': goalId,
        'source': source,
        'observed_at': observedAt,
        'updated_at': updatedAt,
      };
}

/// How a repeating subtask comes back (#102).
enum RecurrenceKind {
  /// Every day.
  daily,

  /// On one or more weekdays.
  weekly,

  /// Every N days, counted from the last completion.
  everyNDays,

  /// On a day of the month, clamped to the last day of a shorter month.
  monthly,

  /// Every N months, on the day of the month the subtask was last completed.
  everyNMonths,
}

/// A subtask's repeat rule: one small object, stored as JSON in one column.
///
/// It is deliberately a value type with no clock in it. Every date it produces
/// comes from a completion date key the caller passes in, so the same rule
/// answers the same way on any device and in any timezone the user is in.
class RecurrenceRule {
  const RecurrenceRule({
    required this.kind,
    this.weekdays = const [],
    this.intervalDays = 0,
    this.dayOfMonth = 0,
    this.intervalMonths = 0,
  });

  /// Every day.
  static const RecurrenceRule daily = RecurrenceRule(kind: RecurrenceKind.daily);

  /// On [days], ISO weekdays 1..7 (Monday..Sunday). Anything outside that
  /// range is dropped; a rule left with no weekday is not a rule.
  factory RecurrenceRule.weekly(Iterable<int> days) => RecurrenceRule(
        kind: RecurrenceKind.weekly,
        weekdays: days.where((d) => d >= 1 && d <= 7).toSet().toList()..sort(),
      );

  /// Every [days] days, counted from the day the subtask was last completed.
  factory RecurrenceRule.everyNDays(int days) => RecurrenceRule(
        kind: RecurrenceKind.everyNDays,
        intervalDays: days.clamp(1, 365),
      );

  /// On [day] of every month, 1..31.
  factory RecurrenceRule.monthly(int day) => RecurrenceRule(
        kind: RecurrenceKind.monthly,
        dayOfMonth: day.clamp(1, 31),
      );

  /// Every [months] months, on the day of the month it was last completed.
  ///
  /// «كل شهرين» is 2. The day is not stored: it comes from the completion date
  /// every time, so a rule set on the 31st clamps into February and stays on
  /// the day it landed on afterwards.
  /// A stored 0 or a negative is not quietly rounded up to "every month": the
  /// factory only caps the top, and [isValid] rejects anything under one, so an
  /// unreadable rule reads as no rule.
  factory RecurrenceRule.everyNMonths(int months) => RecurrenceRule(
        kind: RecurrenceKind.everyNMonths,
        intervalMonths: months > 120 ? 120 : months,
      );

  final RecurrenceKind kind;

  /// ISO weekdays 1..7, for [RecurrenceKind.weekly].
  final List<int> weekdays;

  /// N, for [RecurrenceKind.everyNDays].
  final int intervalDays;

  /// Day of month 1..31, for [RecurrenceKind.monthly].
  final int dayOfMonth;

  /// N, for [RecurrenceKind.everyNMonths].
  final int intervalMonths;

  /// True when the rule can actually produce a date.
  bool get isValid {
    switch (kind) {
      case RecurrenceKind.weekly:
        return weekdays.isNotEmpty;
      case RecurrenceKind.everyNDays:
        return intervalDays >= 1;
      case RecurrenceKind.monthly:
        return dayOfMonth >= 1 && dayOfMonth <= 31;
      case RecurrenceKind.everyNMonths:
        return intervalMonths >= 1;
      case RecurrenceKind.daily:
        return true;
    }
  }

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        if (kind == RecurrenceKind.weekly) 'weekdays': weekdays,
        if (kind == RecurrenceKind.everyNDays) 'days': intervalDays,
        if (kind == RecurrenceKind.monthly) 'day': dayOfMonth,
        if (kind == RecurrenceKind.everyNMonths) 'months': intervalMonths,
      };

  /// Reads a stored rule, or null when there is nothing usable there.
  ///
  /// Null is not "daily": a subtask that never repeated must not start
  /// repeating because its row predates the feature or a future build wrote a
  /// kind this one does not know.
  static RecurrenceRule? tryParse(Object? raw) {
    Object? decoded = raw;
    if (raw is String) {
      if (raw.trim().isEmpty) return null;
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        return null;
      }
    }
    if (decoded is! Map) return null;
    final kindName = decoded['kind'];
    RecurrenceKind? kind;
    for (final k in RecurrenceKind.values) {
      if (k.name == kindName) kind = k;
    }
    if (kind == null) return null;
    final RecurrenceRule rule;
    switch (kind) {
      case RecurrenceKind.daily:
        rule = RecurrenceRule.daily;
      case RecurrenceKind.weekly:
        final rawDays = decoded['weekdays'];
        if (rawDays is! List) return null;
        rule = RecurrenceRule.weekly(
          rawDays.map((d) => d is num ? d.toInt() : 0),
        );
      case RecurrenceKind.everyNDays:
        final days = decoded['days'];
        if (days is! num) return null;
        rule = RecurrenceRule.everyNDays(days.toInt());
      case RecurrenceKind.monthly:
        final day = decoded['day'];
        if (day is! num) return null;
        rule = RecurrenceRule.monthly(day.toInt());
      case RecurrenceKind.everyNMonths:
        final months = decoded['months'];
        if (months is! num) return null;
        rule = RecurrenceRule.everyNMonths(months.toInt());
    }
    return rule.isValid ? rule : null;
  }

  /// The rule as the one TEXT column stores it.
  String encode() => jsonEncode(toJson());

  @override
  bool operator ==(Object other) =>
      other is RecurrenceRule &&
      other.kind == kind &&
      other.intervalDays == intervalDays &&
      other.dayOfMonth == dayOfMonth &&
      other.intervalMonths == intervalMonths &&
      _sameDays(other.weekdays, weekdays);

  @override
  int get hashCode => Object.hash(
        kind,
        intervalDays,
        dayOfMonth,
        intervalMonths,
        Object.hashAll(weekdays),
      );

  static bool _sameDays(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  String toString() => 'RecurrenceRule(${encode()})';
}

class GoalMilestone {
  final String id;
  final String goalId;
  final String text;
  final bool done;
  final int spentMinutes;

  /// The day the task is meant for, `YYYY-MM-DD`, or null when the user did
  /// not say. Null is not today: a task with no date carries no date.
  final String? dueDate;

  /// The clock time the task is meant for, `HH:MM`, or null.
  final String? dueTime;

  /// The repeat rule, or null for a one-shot subtask (#102).
  ///
  /// Null is not "daily": a subtask that never repeated must not start
  /// repeating because a row predates the feature.
  final RecurrenceRule? recurrence;

  /// The date key (yyyy-MM-dd, local) the subtask was last ticked done, or
  /// null when it has never been completed.
  ///
  /// A repeat rule counts from here, and a reopen keeps it: the subtask's next
  /// period is measured from the day the work was actually finished, not from
  /// the day the app noticed it.
  final String? completedAt;

  /// P1..P4, or null for «بدون أولوية».
  ///
  /// Null is not P4. A subtask nobody ranked must not claim a rank, the same
  /// way a missing mood is not a mediocre day (#48): defaulting here would
  /// invent a priority the user never chose.
  final int? priority;

  GoalMilestone({
    required this.id,
    required this.goalId,
    required this.text,
    this.done = false,
    this.spentMinutes = 0,
    this.priority,
    this.dueDate,
    this.dueTime,
    this.recurrence,
    this.completedAt,
  });

  GoalMilestone copyWith({
    String? id,
    String? goalId,
    String? text,
    bool? done,
    int? spentMinutes,
    int? priority,
    bool clearPriority = false,
    String? dueDate,
    bool clearDueDate = false,
    String? dueTime,
    bool clearDueTime = false,
    RecurrenceRule? recurrence,
    bool clearRecurrence = false,
    String? completedAt,
    bool clearCompletedAt = false,
  }) {
    return GoalMilestone(
      id: id ?? this.id,
      goalId: goalId ?? this.goalId,
      text: text ?? this.text,
      done: done ?? this.done,
      spentMinutes: spentMinutes ?? this.spentMinutes,
      priority: clearPriority ? null : (priority ?? this.priority),
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      dueTime: clearDueTime ? null : (dueTime ?? this.dueTime),
      recurrence: clearRecurrence ? null : (recurrence ?? this.recurrence),
      completedAt:
          clearCompletedAt ? null : (completedAt ?? this.completedAt),
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'goal_id': goalId,
        'text': text,
        'done': done ? 1 : 0,
        'spent_minutes': spentMinutes,
        // Written even when null, so a re-save clears the old rank instead of
        // leaving a stale one in the row.
        'priority': priority,
        // Same rule for the quick-add fields (#104): the key is always there,
        // so clearing a chip on the way back in really clears the column.
        'due_date': dueDate,
        'due_time': dueTime,
        // The v14 quick-add column is dead now that #102's rule is canonical:
        // written as null so a re-save clears whatever the stand-in left there.
        'recurrence': null,
        // One TEXT column holding the rule's JSON. Written even when null, so
        // clearing a rule clears the row rather than leaving the old one.
        'recurrence_rule': recurrence?.encode(),
        'completed_at': completedAt,
      };

  factory GoalMilestone.fromDbMap(Map<String, dynamic> map) => GoalMilestone(
        id: map['id'] as String,
        goalId: map['goal_id'] as String,
        text: map['text'] as String,
        done: (map['done'] as num? ?? 0) == 1,
        spentMinutes: (map['spent_minutes'] as num?)?.toInt() ?? 0,
        // No `?? 3`: a row written before v12, or by an older client, has no
        // priority, and that is «محددهاش» rather than a P3 nobody chose.
        priority: (map['priority'] as num?)?.toInt(),
        dueDate: map['due_date'] as String?,
        dueTime: map['due_time'] as String?,
        // The single reader of a stored rule. A missing, empty or unreadable
        // value is "no rule", never a daily one. The v14 `recurrence` column
        // is not read: #102's rule is canonical.
        recurrence: RecurrenceRule.tryParse(map['recurrence_rule']),
        completedAt: dateKeyOrNull(map['completed_at']),
      );
}

/// The five states a subtask's priority can be in: P1, P2, P3, P4, or none.
const List<int> milestonePriorities = [1, 2, 3, 4];

/// The rank a priority sorts by. P1..P4 sort as 1..4; no priority sorts after
/// all of them, so an unranked subtask can never jump ahead of a ranked one.
int milestonePriorityRank(int? priority) =>
    priority != null && priority >= 1 && priority <= 4 ? priority : 5;

/// Arabic label for one priority state, used by the picker's menu.
String milestonePriorityLabel(int? priority) =>
    priority == null ? 'بدون أولوية' : 'أولوية $priority';

/// The timer picker's order: priority first, then the list's own order.
///
/// The list arrives in stored `position` order, so falling back to the input
/// index makes `position` the tie-break inside a priority group and keeps the
/// sort stable. A subtask with no priority goes last.
///
/// This is the picker's rule only. The goals screen keeps the user's manual
/// order untouched, because dragging is his own explicit ordering.
List<GoalMilestone> sortMilestonesByPriority(List<GoalMilestone> milestones) {
  final indexed = <(int, GoalMilestone)>[
    for (var i = 0; i < milestones.length; i++) (i, milestones[i]),
  ];
  indexed.sort((a, b) {
    final byRank = milestonePriorityRank(a.$2.priority)
        .compareTo(milestonePriorityRank(b.$2.priority));
    if (byRank != 0) return byRank;
    return a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

class Goal {
  final String id;
  final String title;
  final String category;
  final int targetHours;
  final int loggedHours;
  final int loggedMinutes;
  final String? deadline;
  final String? lastWorkedDate;

  /// Optional project/list grouping (e.g. "تخرج", "تطوير ساعتي").
  final String? project;

  /// Free-form user tags attached to this goal.
  final List<String> tags;
  final List<GoalMilestone> milestones;
  final int updatedAt;
  final int? deletedAt;

  /// Spaced repetition (#175). The gaps are this goal's own; empty means the
  /// app default. The two dates are day keys, because a lecture comes back on
  /// a day, not at an hour.
  final List<int> reviewIntervals;
  final int reviewStage;
  final String? reviewStartedDate;
  final String? lastReviewedDate;

  Goal({
    required this.id,
    required this.title,
    required this.category,
    required this.targetHours,
    this.loggedHours = 0,
    int? loggedMinutes,
    this.deadline,
    this.lastWorkedDate,
    String? project,
    List<String> tags = const [],
    this.milestones = const [],
    int? updatedAt,
    this.deletedAt,
    List<int> reviewIntervals = const [],
    this.reviewStage = 0,
    this.reviewStartedDate,
    this.lastReviewedDate,
  })  : project = parseProject(project),
        reviewIntervals = List<int>.unmodifiable(reviewIntervals),
        tags = parseTags(tags),
        loggedMinutes = loggedMinutes ?? (loggedHours * 60),
        updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  static String? parseProject(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static List<String> parseTags(Object? raw) {
    Iterable<dynamic>? items;
    if (raw is List) {
      items = raw;
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) items = decoded;
      } catch (_) {}
    }
    if (items == null) return const [];
    final seen = <String>{};
    final out = <String>[];
    for (final item in items) {
      final cleaned = item?.toString().trim().replaceFirst(RegExp(r'^#+'), '') ?? '';
      if (cleaned.isNotEmpty && seen.add(cleaned)) {
        out.add(cleaned);
      }
    }
    return List.unmodifiable(out);
  }

  bool get isDeleted => deletedAt != null;

  int get totalLoggedMinutes =>
      loggedMinutes > 0 ? loggedMinutes : (loggedHours * 60);

  double get hoursProgress {
    if (targetHours <= 0) return 0;
    return (totalLoggedMinutes / (targetHours * 60.0)).clamp(0.0, 1.0);
  }

  double get progress {
    if (targetHours > 0) {
      return hoursProgress;
    }
    if (milestones.isNotEmpty) {
      final completed = milestones.where((m) => m.done).length;
      return completed / milestones.length;
    }
    return 0;
  }

  int get progressPercent => (progress * 100).round();

  /// Days since the goal was last worked on, or null when it never was.
  /// Returning 3 for "never" made a goal created today read as stale for
  /// three days; the absence of a date is not a measurement.
  int? get staleDays {
    if (lastWorkedDate == null || lastWorkedDate!.isEmpty) return null;
    final dt = DateTime.tryParse(lastWorkedDate!);
    if (dt == null) return null;
    return DateTime.now().difference(dt).inDays.clamp(0, 999);
  }

  bool get isStale {
    if (progressPercent >= 100) return false;
    final days = staleDays;
    if (days == null) return false;
    return days >= 3;
  }

  /// Reads the stored gaps. Missing or unreadable means "not scheduled".
  static List<int> parseReviewIntervals(Object? raw) {
    Iterable<dynamic>? items;
    if (raw is List) {
      items = raw;
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) items = decoded;
      } catch (_) {
        return const <int>[];
      }
    }
    if (items == null) return const <int>[];
    return List<int>.unmodifiable(<int>[
      for (final item in items)
        if (item is num && item > 0) item.toInt(),
    ]);
  }

  /// The spaced-repetition state of this goal (#175).
  ///
  /// A goal with no start date has never been scheduled: it is not due and it
  /// is counted nowhere, so turning the feature on does not flood the list
  /// with every goal that already exists.
  ReviewSchedule get reviewSchedule {
    final anchor = DateTime.tryParse(reviewStartedDate ?? '');
    return ReviewSchedule(
      intervals: reviewIntervals.isEmpty
          ? const <int>[3, 7, 21]
          : reviewIntervals,
      stage: reviewStage,
      lastReviewedAt: DateTime.tryParse(lastReviewedDate ?? '') ?? anchor,
    );
  }

  bool get hasReviewSchedule => reviewStartedDate != null;

  DateTime? get nextReviewDate =>
      hasReviewSchedule ? reviewSchedule.nextDueAt : null;

  bool reviewDueOn(DateTime now) =>
      hasReviewSchedule && reviewSchedule.isDue(now);

  Goal copyWith({
    String? id,
    String? title,
    String? category,
    int? targetHours,
    int? loggedHours,
    int? loggedMinutes,
    String? deadline,
    bool clearDeadline = false,
    String? lastWorkedDate,
    String? project,
    bool clearProject = false,
    List<String>? tags,
    List<GoalMilestone>? milestones,
    int? updatedAt,
    int? deletedAt,
    List<int>? reviewIntervals,
    int? reviewStage,
    String? reviewStartedDate,
    bool clearReviewStartedDate = false,
    String? lastReviewedDate,
  }) {
    return Goal(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      targetHours: targetHours ?? this.targetHours,
      loggedHours: loggedHours ?? this.loggedHours,
      loggedMinutes: loggedMinutes ??
          (loggedHours != null ? loggedHours * 60 : this.loggedMinutes),
      deadline: clearDeadline ? null : (deadline ?? this.deadline),
      lastWorkedDate: lastWorkedDate ?? this.lastWorkedDate,
      project: clearProject ? null : (project ?? this.project),
      tags: tags ?? this.tags,
      milestones: milestones ?? this.milestones,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
      deletedAt: deletedAt ?? this.deletedAt,
      reviewIntervals: reviewIntervals ?? this.reviewIntervals,
      reviewStage: reviewStage ?? this.reviewStage,
      reviewStartedDate: clearReviewStartedDate
          ? null
          : (reviewStartedDate ?? this.reviewStartedDate),
      lastReviewedDate: lastReviewedDate ?? this.lastReviewedDate,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'title': title,
        'category': category,
        'target_hours': targetHours,
        'logged_hours': loggedHours,
        'logged_minutes': loggedMinutes,
        'deadline': deadline,
        'last_worked_date': lastWorkedDate,
        'project': project,
        'tags_json': tags.isEmpty ? null : jsonEncode(tags),
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'review_intervals_json':
            reviewIntervals.isEmpty ? null : jsonEncode(reviewIntervals),
        'review_stage': reviewStage,
        'review_started_date': reviewStartedDate,
        'last_reviewed_date': lastReviewedDate,
      };

  Map<String, dynamic> toCloudJson({String? userId}) => {
        'id': id,
        if (userId != null) 'user_id': userId,
        'title': title,
        'category': category,
        'target_hours': targetHours,
        'logged_hours': loggedHours,
        'logged_minutes': loggedMinutes,
        'deadline': deadline,
        'last_worked_date': lastWorkedDate,
        'project': project,
        'tags': tags,
        'milestones': milestones.map((m) => m.toDbMap()).toList(),
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'review_intervals': reviewIntervals,
        'review_stage': reviewStage,
        'review_started_date': reviewStartedDate,
        'last_reviewed_date': lastReviewedDate,
      };

  factory Goal.fromDbMap(
    Map<String, dynamic> map, {
    List<GoalMilestone> milestones = const [],
  }) =>
      Goal(
        id: map['id'] as String,
        title: map['title'] as String,
        category: map['category'] as String? ?? 'عمل',
        targetHours: (map['target_hours'] as num?)?.toInt() ?? 10,
        loggedHours: (map['logged_hours'] as num?)?.toInt() ?? 0,
        loggedMinutes: (map['logged_minutes'] as num?)?.toInt() ??
            (((map['logged_hours'] as num?)?.toInt() ?? 0) * 60),
        deadline: map['deadline'] as String?,
        lastWorkedDate: map['last_worked_date'] as String?,
        project: parseProject(map['project']),
        tags: parseTags(map['tags_json'] ?? map['tags']),
        reviewIntervals: parseReviewIntervals(
          map['review_intervals_json'] ?? map['review_intervals'],
        ),
        reviewStage: (map['review_stage'] as num?)?.toInt() ?? 0,
        reviewStartedDate: map['review_started_date'] as String?,
        lastReviewedDate: map['last_reviewed_date'] as String?,
        milestones: milestones,
        updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
        deletedAt: (map['deleted_at'] as num?)?.toInt(),
      );
}

/// A named date the user is counting down to: an exam, a submission, a trip.
///
/// It is not a goal: it carries no hours and no work, only a day that arrives.
/// The day is a `YYYY-MM-DD` key, so the days left are calendar days and a DST
/// change cannot add or lose one.
class Countdown {
  final String id;
  final String title;
  final String date; // YYYY-MM-DD
  final String? emoji;

  /// The order the user sees, lowest first.
  final int position;

  /// Last-write-wins stamp for cloud sync, and the tombstone marker.
  final int updatedAt;
  final int? deletedAt;

  Countdown({
    required this.id,
    required this.title,
    required this.date,
    this.emoji,
    this.position = 0,
    int? updatedAt,
    this.deletedAt,
  }) : updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  bool get isDeleted => deletedAt != null;

  /// Days left until [date]: 0 on the day itself, negative once it has passed,
  /// null when the key cannot be read.
  int? daysLeft({DateTime? now}) => daysUntilDateKey(date, now: now);

  /// «النهاردة», «بكرة», «باقي N يوم» or «فات N يوم»; null for a bad key.
  String? wording({DateTime? now}) {
    final days = daysLeft(now: now);
    return days == null ? null : countdownWording(days);
  }

  Countdown copyWith({
    String? id,
    String? title,
    String? date,
    String? emoji,
    bool clearEmoji = false,
    int? position,
    int? updatedAt,
    int? deletedAt,
  }) {
    return Countdown(
      id: id ?? this.id,
      title: title ?? this.title,
      date: date ?? this.date,
      emoji: clearEmoji ? null : (emoji ?? this.emoji),
      position: position ?? this.position,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'title': title,
        'date': date,
        'emoji': emoji,
        'position': position,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };

  Map<String, dynamic> toCloudJson({String? userId}) => {
        ...toDbMap(),
        if (userId != null) 'user_id': userId,
      };

  factory Countdown.fromDbMap(Map<String, dynamic> map) => Countdown(
        id: map['id'] as String,
        title: map['title'] as String? ?? '',
        date: map['date'] as String? ?? '',
        emoji: map['emoji'] as String?,
        position: (map['position'] as num?)?.toInt() ?? 0,
        updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
        deletedAt: (map['deleted_at'] as num?)?.toInt(),
      );
}

/// The Arabic day count for [days] (sign ignored): 1 يوم, 2 يومين, 3–10 أيام,
/// and 11+ يوم again.
String arabicDayCount(int days) {
  final n = days.abs();
  if (n == 1) return 'يوم';
  if (n == 2) return 'يومين';
  if (n >= 3 && n <= 10) return '$n أيام';
  return '$n يوم';
}

/// The wording under a countdown: today, tomorrow, days left, or how long ago
/// the date passed.
String countdownWording(int days) {
  if (days == 0) return 'النهاردة';
  if (days == 1) return 'بكرة';
  if (days < 0) return 'فات ${arabicDayCount(days)}';
  return 'باقي ${arabicDayCount(days)}';
}

/// Display order: the soonest upcoming first (today included), then the most
/// recently passed, and a row whose date cannot be read last. Tombstones are
/// dropped.
List<Countdown> sortCountdownsForDisplay(
  Iterable<Countdown> items, {
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final sorted = items.where((c) => !c.isDeleted).toList();
  sorted.sort((a, b) {
    final daysA = a.daysLeft(now: at);
    final daysB = b.daysLeft(now: at);
    if (daysA == null && daysB == null) return a.title.compareTo(b.title);
    if (daysA == null) return 1;
    if (daysB == null) return -1;
    final aUpcoming = daysA >= 0;
    final bUpcoming = daysB >= 0;
    if (aUpcoming != bUpcoming) return aUpcoming ? -1 : 1;
    if (daysA != daysB) {
      // Upcoming: the nearest first. Past: the most recent first.
      return aUpcoming ? daysA.compareTo(daysB) : daysB.compareTo(daysA);
    }
    final byPosition = a.position.compareTo(b.position);
    return byPosition != 0 ? byPosition : a.title.compareTo(b.title);
  });
  return sorted;
}

/// One stretch of a Pomodoro session spent on a single subtask.
///
/// A session is split when the user finishes the active subtask while the
/// timer keeps running and carries on with another one: each stretch keeps the
/// subtask that was on screen while its minutes were spent.
class PomodoroSegment {
  final String? goalId;
  final String? milestoneId;
  final int minutes;

  PomodoroSegment({this.goalId, this.milestoneId, required this.minutes});

  Map<String, dynamic> toJson() => {
        'goal_id': goalId,
        'milestone_id': milestoneId,
        'minutes': minutes,
      };

  factory PomodoroSegment.fromJson(Map<String, dynamic> map) => PomodoroSegment(
        goalId: map['goal_id'] as String?,
        milestoneId: map['milestone_id'] as String?,
        minutes: (map['minutes'] as num?)?.toInt() ?? 0,
      );
}

/// Reads a stored segment list, either as the database's JSON string or as the
/// list a restored session carries. A malformed split reads as no split: it
/// must never cost the session itself.
List<PomodoroSegment> decodePomodoroSegments(Object? raw) {
  Object? source = raw;
  if (source is String) {
    if (source.isEmpty) return const [];
    try {
      source = jsonDecode(source);
    } catch (_) {
      return const [];
    }
  }
  if (source is! List) return const [];
  return source
      .whereType<Map>()
      .map((m) => PomodoroSegment.fromJson(Map<String, dynamic>.from(m)))
      .toList();
}

/// Minutes a finished session credits to each goal and each subtask.
///
/// [segments] are the stretches the session spent on each subtask. Whatever
/// they do not claim (a session that was never split, or a split that adds up
/// to less than the session) falls to the session's own [goalId] and
/// [milestoneId].
({Map<String, int> byGoal, Map<String, int> byMilestone}) pomodoroAttribution({
  required int totalMinutes,
  List<PomodoroSegment> segments = const [],
  String? goalId,
  String? milestoneId,
}) {
  final byGoal = <String, int>{};
  final byMilestone = <String, int>{};
  var claimed = 0;
  for (final segment in segments) {
    if (segment.minutes <= 0) continue;
    claimed += segment.minutes;
    final goal = segment.goalId;
    if (goal != null && goal.isNotEmpty) {
      byGoal[goal] = (byGoal[goal] ?? 0) + segment.minutes;
    }
    final milestone = segment.milestoneId;
    if (milestone != null && milestone.isNotEmpty) {
      byMilestone[milestone] = (byMilestone[milestone] ?? 0) + segment.minutes;
    }
  }
  final unclaimed = totalMinutes - claimed;
  if (unclaimed > 0) {
    if (goalId != null && goalId.isNotEmpty) {
      byGoal[goalId] = (byGoal[goalId] ?? 0) + unclaimed;
    }
    if (milestoneId != null && milestoneId.isNotEmpty) {
      byMilestone[milestoneId] = (byMilestone[milestoneId] ?? 0) + unclaimed;
    }
  }
  return (byGoal: byGoal, byMilestone: byMilestone);
}

class PomodoroSession {
  final String id;
  final String date; // YYYY-MM-DD
  final int startedAt; // epoch ms
  final int durationMinutes;

  /// The length the phase was planned for when it started, while
  /// [durationMinutes] stays the time actually spent (#92 §8.4). Null for a
  /// row written before the column existed and for a hand-logged session,
  /// which never had a planned length to depart from.
  final int? plannedMinutes;

  // ---------- Passive focus telemetry (#92) ----------
  //
  // Every one of these is nullable and none has a default, because the rule
  // the whole dataset rests on is that a zero is a measurement and a null is
  // the absence of one. A row written before v17, a hand-logged session and a
  // platform that cannot see a signal all read back null; a live session that
  // finished without a pause reads back 0.

  /// Pause presses during the session.
  final int? pauseCount;

  /// Total paused seconds, counted only while the session was running.
  final int? totalPauseSec;

  /// Android only: times the user left the app with the screen on. Always null
  /// on desktop, where losing focus is not absence (see [unfocusedSec]).
  final int? awayCount;

  /// Android only, same rule as [awayCount].
  final int? awaySec;

  /// One of [reasonCompleted], [reasonCancelled], [reasonAbandoned],
  /// [reasonManual]. Null on rows written before v17.
  final String? endedReason;

  /// Whether the break after this session was skipped. Null while the app has
  /// no skip action to observe.
  final bool? breakSkipped;

  /// The real local hour (0-23) the session started in. Stored rather than
  /// derived: the hour is a fact about the moment that a later timezone or DST
  /// change cannot reproduce.
  final int? localHour;

  /// ISO weekday (1-7) of [date].
  final int? dayOfWeek;

  /// The user's own 1-4 rating of the session, one tap, completed sessions
  /// only. Null when the user ignored or dismissed it.
  final int? energyRating;

  /// One of [sourceLive], [sourceManual], [sourceLegacy]. Set on every row
  /// this build writes; `legacy` is stamped by the v17 migration.
  final String? telemetrySource;

  /// What the app proposed as the session length, when it actually put a
  /// proposal in front of the user. Null means nothing was proposed, which is
  /// not the same as proposing the length the settings already had.
  final int? suggestedMinutes;

  /// The longest unbroken stretch of running focus inside the session.
  final int? longestFocusSec;

  /// How long focus lasted before the first pause. Null when the session never
  /// paused: no pause is not a pause at zero seconds.
  final int? timeToFirstPauseSec;

  /// Completed sessions already done on the day this one started, read before
  /// this session added anything.
  final int? sessionsTodayBefore;

  /// Focus minutes already banked on the day this one started, same rule.
  final int? focusMinutesTodayBefore;

  /// The device's UTC offset, in minutes, at session start.
  final int? utcOffsetMin;

  /// Which signal definition wrote this row. [telemetryVersionCurrent] for
  /// live rows, null for legacy ones, where no definition applied.
  final int? telemetryVersion;

  /// Desktop only: seconds the window was unfocused or minimised. Losing focus
  /// is not absence, so it lives in its own column.
  final int? unfocusedSec;

  /// `android`, `windows`, `ios`, `macos` or `linux` at write time.
  final String? platform;

  /// How many times a finished session changed device via hand-off (#v18).
  /// Null for pre-v18 rows where hand-off was not recorded.
  final int? handoffCount;

  final String? goalId;
  final String? milestoneId;
  final String taskText;
  final bool isManual;
  final int xpEarned;
  final bool hardMode;

  /// The subtasks this session was split across, oldest stretch first.
  /// Empty for a session that stayed on one subtask the whole way.
  final List<PomodoroSegment> segments;

  /// Last-write-wins stamp for cloud sync, and the tombstone marker.
  final int updatedAt;
  final int? deletedAt;

  bool get isDeleted => deletedAt != null;

  static const String reasonCompleted = 'completed';
  static const String reasonCancelled = 'cancelled';
  static const String reasonAbandoned = 'abandoned';
  static const String reasonManual = 'manual';

  static const String sourceLive = 'live';
  static const String sourceManual = 'manual';
  static const String sourceLegacy = 'legacy';

  /// The signal definition this build writes. A future change to what a column
  /// means bumps it, so training can exclude rows written under the old
  /// definition instead of mixing two meanings in one column.
  static const int telemetryVersionCurrent = 1;

  /// True when this row is a session the user actually completed, logged by
  /// hand, or wrote before telemetry existed (#92).
  ///
  /// A cancelled or abandoned row is recorded for the dataset and is not a
  /// session: it earned no XP, credited no goal, and must not move any counter
  /// the user sees. Every reader asks this one question rather than writing its
  /// own filter, which is what keeps the streak, the achievements, the quests,
  /// the insights card and the goal breakdown from drifting apart.
  bool get countsAsSession =>
      endedReason == null || // legacy rows, written before v17
      endedReason == reasonCompleted ||
      endedReason == reasonManual;

  PomodoroSession({
    required this.id,
    required this.date,
    required this.startedAt,
    required this.durationMinutes,
    this.plannedMinutes,
    this.pauseCount,
    this.totalPauseSec,
    this.awayCount,
    this.awaySec,
    this.endedReason,
    this.breakSkipped,
    this.localHour,
    this.dayOfWeek,
    this.energyRating,
    this.telemetrySource,
    this.suggestedMinutes,
    this.longestFocusSec,
    this.timeToFirstPauseSec,
    this.sessionsTodayBefore,
    this.focusMinutesTodayBefore,
    this.utcOffsetMin,
    this.telemetryVersion,
    this.unfocusedSec,
    this.platform,
    this.handoffCount,
    this.goalId,
    this.milestoneId,
    this.taskText = '',
    this.isManual = false,
    this.xpEarned = 0,
    this.hardMode = false,
    this.segments = const [],
    int? updatedAt,
    this.deletedAt,
  }) : updatedAt = updatedAt ?? startedAt;

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'date': date,
        'started_at': startedAt,
        'duration_minutes': durationMinutes,
        'planned_minutes': plannedMinutes,
        // Always written, even when null, so re-saving a row cannot resurrect
        // a stale value from the row it replaced.
        'pause_count': pauseCount,
        'total_pause_sec': totalPauseSec,
        'away_count': awayCount,
        'away_sec': awaySec,
        'ended_reason': endedReason,
        'break_skipped': breakSkipped == null ? null : (breakSkipped! ? 1 : 0),
        'local_hour': localHour,
        'day_of_week': dayOfWeek,
        'energy_rating': energyRating,
        'telemetry_source': telemetrySource,
        'suggested_minutes': suggestedMinutes,
        'longest_focus_sec': longestFocusSec,
        'time_to_first_pause_sec': timeToFirstPauseSec,
        'sessions_today_before': sessionsTodayBefore,
        'focus_minutes_today_before': focusMinutesTodayBefore,
        'utc_offset_min': utcOffsetMin,
        'telemetry_version': telemetryVersion,
        'unfocused_sec': unfocusedSec,
        'platform': platform,
        'handoff_count': handoffCount,
        'goal_id': goalId,
        'milestone_id': milestoneId,
        'task_text': taskText,
        'is_manual': isManual ? 1 : 0,
        'xp_earned': xpEarned,
        'hard_mode': hardMode ? 1 : 0,
        'segments_json': segments.isEmpty
            ? null
            : jsonEncode(segments.map((s) => s.toJson()).toList()),
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };

  factory PomodoroSession.fromDbMap(Map<String, dynamic> map) =>
      PomodoroSession(
        id: map['id'] as String,
        date: map['date'] as String,
        startedAt: (map['started_at'] as num?)?.toInt() ?? 0,
        durationMinutes: (map['duration_minutes'] as num?)?.toInt() ?? 25,
        // Null is not zero: a row that predates the column has no planned
        // length, and a `?? 0` here would invent one.
        plannedMinutes: (map['planned_minutes'] as num?)?.toInt(),
        // No `?? 0` on any of these: every fallback would turn "not measured"
        // into a measurement, which is the one thing this schema exists to
        // avoid (#92).
        pauseCount: (map['pause_count'] as num?)?.toInt(),
        totalPauseSec: (map['total_pause_sec'] as num?)?.toInt(),
        awayCount: (map['away_count'] as num?)?.toInt(),
        awaySec: (map['away_sec'] as num?)?.toInt(),
        endedReason: map['ended_reason'] as String?,
        breakSkipped: (map['break_skipped'] as num?) == null
            ? null
            : (map['break_skipped'] as num).toInt() == 1,
        localHour: (map['local_hour'] as num?)?.toInt(),
        dayOfWeek: (map['day_of_week'] as num?)?.toInt(),
        energyRating: (map['energy_rating'] as num?)?.toInt(),
        telemetrySource: map['telemetry_source'] as String?,
        suggestedMinutes: (map['suggested_minutes'] as num?)?.toInt(),
        longestFocusSec: (map['longest_focus_sec'] as num?)?.toInt(),
        timeToFirstPauseSec: (map['time_to_first_pause_sec'] as num?)?.toInt(),
        sessionsTodayBefore: (map['sessions_today_before'] as num?)?.toInt(),
        focusMinutesTodayBefore:
            (map['focus_minutes_today_before'] as num?)?.toInt(),
        utcOffsetMin: (map['utc_offset_min'] as num?)?.toInt(),
        telemetryVersion: (map['telemetry_version'] as num?)?.toInt(),
        unfocusedSec: (map['unfocused_sec'] as num?)?.toInt(),
        platform: map['platform'] as String?,
        handoffCount: (map['handoff_count'] as num?)?.toInt(),
        goalId: map['goal_id'] as String?,
        milestoneId: map['milestone_id'] as String?,
        taskText: map['task_text'] as String? ?? '',
        isManual: (map['is_manual'] as num? ?? 0) == 1,
        xpEarned: (map['xp_earned'] as num?)?.toInt() ?? 0,
        hardMode: (map['hard_mode'] as num? ?? 0) == 1,
        segments: decodePomodoroSegments(map['segments_json']),
        updatedAt: (map['updated_at'] as num?)?.toInt() ??
            (map['started_at'] as num?)?.toInt(),
        deletedAt: (map['deleted_at'] as num?)?.toInt(),
      );
}

class CalendarEventItem {
  final String id;
  final String date;
  final int startHour;
  final int endHour;
  final String title;

  CalendarEventItem({
    required this.id,
    required this.date,
    required this.startHour,
    required this.endHour,
    required this.title,
  });

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'date': date,
        'start_hour': startHour,
        'end_hour': endHour,
        'title': title,
      };

  factory CalendarEventItem.fromDbMap(Map<String, dynamic> map) =>
      CalendarEventItem(
        id: map['id'] as String,
        date: map['date'] as String,
        startHour: (map['start_hour'] as num).toInt(),
        endHour: (map['end_hour'] as num).toInt(),
        title: map['title'] as String,
      );
}

class LeaderboardPlayer {
  final String id;
  final String name;
  final String avatarEmoji;
  final int xp;
  final int streakDays;
  final bool isCurrentUser;

  LeaderboardPlayer({
    required this.id,
    required this.name,
    required this.avatarEmoji,
    required this.xp,
    required this.streakDays,
    this.isCurrentUser = false,
  });
}

enum ReminderMode { alarm, notification }

/// Default Supabase project of the Saaty app.
/// Can be overridden at build time with --dart-define=SUPABASE_URL=...
const String kDefaultSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://pwmbpzgxhddyupknfzue.supabase.co',
);

/// Typo shipped in v1.7.0 (`dyupkntfzue` instead of `ddyupknfzue`).
/// Existing installs that persisted this URL are migrated to
/// [kDefaultSupabaseUrl] on load.
const String kLegacyTypoSupabaseUrl =
    'https://pwmbpzgxhdyupkntfzue.supabase.co';

/// Public anon key of the same project (safe to ship in the app).
/// Can be overridden at build time with --dart-define=SUPABASE_ANON_KEY=...
const String kDefaultSupabaseAnonKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: 'sb_publishable_mny6Sx7puhqBI9PoO-nt4g_z1SWuSug',
);

class AppSettings {
  final ReminderMode reminderMode;
  final String notificationSoundKey;
  final bool overlayCheckinEnabled;
  final int startHour;
  final int endHour;
  final bool hourlyEnabled;
  final bool recapEnabled;
  final int recapHour;

  /// A reminder on the day a goal's deadline falls, and optionally a few days
  /// before it (#99). On by default: the reminder is the point of the ticket.
  final bool goalDeadlineReminderEnabled;

  /// Local hour of the goal-deadline reminder, the same shape as [recapHour].
  final int goalDeadlineHour;

  /// Days before the deadline for a lead reminder; 0 means the deadline day
  /// only.
  final int goalDeadlineLeadDays;

  /// The gaps a new goal starts its review schedule with (#175). Editable in
  /// settings; 3/7/21 until the user says otherwise.
  final List<int> goalReviewIntervals;

  final int checkinIntervalHours;
  final bool smartDndEnabled;
  final bool autoPushToCalendar;
  final int focusMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final int pomodoroRounds;

  /// Overtime: a focus phase that reaches 00:00 keeps counting up instead of
  /// ending the session and rolling to a break.
  ///
  /// On by default, because it is the behaviour that stops the app
  /// interrupting real work; the off switch exists so nobody is trapped in it.
  final bool overtimeEnabled;
  final bool darkMode;
  final bool hapticsEnabled;
  final bool soundsEnabled;
  final bool flipToFocusEnabled;
  final bool doubleTapToAmoled;

  /// Desktop: closing the window hides it in the tray instead of quitting.
  final bool closeToTray;

  /// Desktop: launch at login, silently in the tray.
  final bool launchAtStartup;

  /// Desktop: the Mini Mode layout, one of `card` (default), `pill` or `dock`.
  /// Stored as a string so the model stays free of the platform layer's enums.
  final String miniModeStyle;

  /// Desktop: keep the running countdown in the tray tooltip. Off means the
  /// tooltip only says the app is there, for a user who does not want the
  /// remaining time on screen while sharing it.
  final bool trayCountdown;
  final bool hardModeDefault;
  final bool foregroundTimerServiceEnabled;
  final bool tourDone;
  final String supabaseUrl;
  final String supabaseAnonKey;
  final String syncUserId;
  final String displayName;
  final int streakFreezes;
  final int totalPomodoros;
  final bool pomodoroMigrated;
  final int bonusXp;
  final int spentXp;
  final List<String> ownedShopItems;
  final String notionToken;
  final String notionDatabaseId;
  final String notionTasksDatabaseId;
  final bool onboardingDone;
  final String avatarEmoji;
  final String friendQuestCode;
  final String friendQuestPartner;
  final int friendQuestTargetHours;
  final bool appLockEnabled;
  final String pinHash;
  final bool e2eeEnabled;
  final String e2eePassphrase;
  final String themeColorKey;
  final String mascotAccessory;
  final int lastCloudSyncAt;

  // Modular feature toggles: switching one off hides its tab and the widgets
  // that only exist to feed that module.
  final bool journalEnabled;

  /// The habit tracker inside السلسلة (#103). Off hides the sub-tab.
  final bool habitsEnabled;
  final bool insightsEnabled;
  final bool streaksEnabled;
  final bool goalsEnabled;
  final bool eisenhowerEnabled;

  // Bottom-tab personalization: the saved order of the tab ids and the tabs
  // the user hid. Home is pinned first and can never be hidden.
  final List<String> bottomTabOrder;
  final List<String> hiddenBottomTabs;

  AppSettings({
    this.reminderMode = ReminderMode.alarm,
    this.notificationSoundKey = 'saaty_bell',
    this.overlayCheckinEnabled = false,
    this.startHour = 8,
    this.endHour = 23,
    this.hourlyEnabled = true,
    this.recapEnabled = false,
    this.recapHour = 21,
    this.goalDeadlineReminderEnabled = true,
    this.goalDeadlineHour = 9,
    this.goalDeadlineLeadDays = 0,
    this.goalReviewIntervals = const <int>[3, 7, 21],
    this.checkinIntervalHours = 1,
    this.smartDndEnabled = true,
    this.autoPushToCalendar = false,
    this.focusMinutes = 50,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.pomodoroRounds = 4,
    this.overtimeEnabled = true,
    this.darkMode = false,
    this.hapticsEnabled = true,
    this.soundsEnabled = true,
    this.flipToFocusEnabled = false,
    this.doubleTapToAmoled = true,
    this.closeToTray = true,
    this.launchAtStartup = false,
    this.miniModeStyle = 'card',
    this.trayCountdown = true,
    this.hardModeDefault = false,
    this.foregroundTimerServiceEnabled = false,
    this.tourDone = false,
    this.supabaseUrl = kDefaultSupabaseUrl,
    this.supabaseAnonKey = kDefaultSupabaseAnonKey,
    this.syncUserId = 'default_user',
    this.displayName = 'أنت',
    this.streakFreezes = 2,
    this.totalPomodoros = 0,
    this.pomodoroMigrated = false,
    this.bonusXp = 0,
    this.spentXp = 0,
    this.ownedShopItems = const [],
    this.notionToken = '',
    this.notionDatabaseId = '',
    this.notionTasksDatabaseId = '',
    this.onboardingDone = false,
    this.avatarEmoji = '🔥',
    this.friendQuestCode = 'SAATY-2027',
    this.friendQuestPartner = '',
    this.friendQuestTargetHours = 12,
    this.appLockEnabled = false,
    this.pinHash = '',
    this.e2eeEnabled = false,
    this.e2eePassphrase = '',
    this.themeColorKey = 'teal',
    this.mascotAccessory = '',
    this.lastCloudSyncAt = 0,
    this.journalEnabled = true,
    this.habitsEnabled = true,
    this.insightsEnabled = true,
    this.streaksEnabled = true,
    this.goalsEnabled = true,
    this.eisenhowerEnabled = false,
    this.bottomTabOrder = const [],
    this.hiddenBottomTabs = const [],
  });

  /// Trimmed Supabase base URL with any trailing slash removed.
  String get supabaseBaseUrl =>
      supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');

  /// True when both Supabase URL and anon/publishable key are configured.
  bool get hasSupabaseConfig =>
      supabaseBaseUrl.isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  /// Headers for Supabase REST calls.
  /// New publishable keys (sb_publishable_...) are not JWTs, so they must go
  /// only in `apikey`. When a Clerk [accessToken] is given it is sent as the
  /// Bearer token so Supabase uses the `authenticated` role for RLS.
  /// Legacy anon keys go in both `apikey` and `Authorization`.
  Map<String, String> supabaseHeaders({
    String? accessToken,
    String? prefer = 'resolution=merge-duplicates',
  }) {
    final key = supabaseAnonKey.trim();
    final token = accessToken?.trim() ?? '';
    final isLegacyJwt =
        !key.startsWith('sb_publishable_') && !key.startsWith('sb_secret_');
    return {
      'apikey': key,
      if (token.isNotEmpty)
        'Authorization': 'Bearer $token'
      else if (isLegacyJwt)
        'Authorization': 'Bearer $key',
      'Content-Type': 'application/json',
      if (prefer != null) 'Prefer': prefer,
    };
  }

  AppSettings copyWith({
    ReminderMode? reminderMode,
    String? notificationSoundKey,
    bool? overlayCheckinEnabled,
    int? startHour,
    int? endHour,
    bool? hourlyEnabled,
    bool? recapEnabled,
    int? recapHour,
    bool? goalDeadlineReminderEnabled,
    int? goalDeadlineHour,
    int? goalDeadlineLeadDays,
    List<int>? goalReviewIntervals,
    int? checkinIntervalHours,
    bool? smartDndEnabled,
    bool? autoPushToCalendar,
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? pomodoroRounds,
    bool? overtimeEnabled,
    bool? darkMode,
    bool? hapticsEnabled,
    bool? soundsEnabled,
    bool? flipToFocusEnabled,
    bool? doubleTapToAmoled,
    bool? closeToTray,
    bool? launchAtStartup,
    String? miniModeStyle,
    bool? trayCountdown,
    bool? hardModeDefault,
    bool? foregroundTimerServiceEnabled,
    bool? tourDone,
    String? supabaseUrl,
    String? supabaseAnonKey,
    String? syncUserId,
    String? displayName,
    int? streakFreezes,
    int? totalPomodoros,
    bool? pomodoroMigrated,
    int? bonusXp,
    int? spentXp,
    List<String>? ownedShopItems,
    String? notionToken,
    String? notionDatabaseId,
    String? notionTasksDatabaseId,
    bool? onboardingDone,
    String? avatarEmoji,
    String? friendQuestCode,
    String? friendQuestPartner,
    int? friendQuestTargetHours,
    bool? appLockEnabled,
    String? pinHash,
    bool? e2eeEnabled,
    String? e2eePassphrase,
    String? themeColorKey,
    String? mascotAccessory,
    int? lastCloudSyncAt,
    bool? journalEnabled,
    bool? habitsEnabled,
    bool? insightsEnabled,
    bool? streaksEnabled,
    bool? goalsEnabled,
    bool? eisenhowerEnabled,
    List<String>? bottomTabOrder,
    List<String>? hiddenBottomTabs,
  }) {
    return AppSettings(
      reminderMode: reminderMode ?? this.reminderMode,
      notificationSoundKey: notificationSoundKey ?? this.notificationSoundKey,
      overlayCheckinEnabled: overlayCheckinEnabled ?? this.overlayCheckinEnabled,
      startHour: startHour ?? this.startHour,
      endHour: endHour ?? this.endHour,
      hourlyEnabled: hourlyEnabled ?? this.hourlyEnabled,
      recapEnabled: recapEnabled ?? this.recapEnabled,
      recapHour: (recapHour ?? this.recapHour).clamp(0, 23),
      goalDeadlineReminderEnabled:
          goalDeadlineReminderEnabled ?? this.goalDeadlineReminderEnabled,
      goalDeadlineHour:
          (goalDeadlineHour ?? this.goalDeadlineHour).clamp(0, 23),
      goalDeadlineLeadDays:
          (goalDeadlineLeadDays ?? this.goalDeadlineLeadDays).clamp(0, 30),
      goalReviewIntervals: normalizeReviewIntervals(
        goalReviewIntervals ?? this.goalReviewIntervals,
      ),
      checkinIntervalHours:
          checkinIntervalHours ?? this.checkinIntervalHours,
      smartDndEnabled: smartDndEnabled ?? this.smartDndEnabled,
      autoPushToCalendar: autoPushToCalendar ?? this.autoPushToCalendar,
      focusMinutes: focusMinutes ?? this.focusMinutes,
      shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
      longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
      pomodoroRounds: (pomodoroRounds ?? this.pomodoroRounds).clamp(1, 8),
      overtimeEnabled: overtimeEnabled ?? this.overtimeEnabled,
      darkMode: darkMode ?? this.darkMode,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      soundsEnabled: soundsEnabled ?? this.soundsEnabled,
      flipToFocusEnabled: flipToFocusEnabled ?? this.flipToFocusEnabled,
      doubleTapToAmoled: doubleTapToAmoled ?? this.doubleTapToAmoled,
      closeToTray: closeToTray ?? this.closeToTray,
      launchAtStartup: launchAtStartup ?? this.launchAtStartup,
      miniModeStyle: miniModeStyle ?? this.miniModeStyle,
      trayCountdown: trayCountdown ?? this.trayCountdown,
      hardModeDefault: hardModeDefault ?? this.hardModeDefault,
      foregroundTimerServiceEnabled:
          foregroundTimerServiceEnabled ?? this.foregroundTimerServiceEnabled,
      tourDone: tourDone ?? this.tourDone,
      supabaseUrl: supabaseUrl ?? this.supabaseUrl,
      supabaseAnonKey: supabaseAnonKey ?? this.supabaseAnonKey,
      syncUserId: syncUserId ?? this.syncUserId,
      displayName: displayName ?? this.displayName,
      streakFreezes: streakFreezes ?? this.streakFreezes,
      totalPomodoros: totalPomodoros ?? this.totalPomodoros,
      pomodoroMigrated: pomodoroMigrated ?? this.pomodoroMigrated,
      bonusXp: bonusXp ?? this.bonusXp,
      spentXp: spentXp ?? this.spentXp,
      ownedShopItems: ownedShopItems ?? this.ownedShopItems,
      notionToken: notionToken ?? this.notionToken,
      notionDatabaseId: notionDatabaseId ?? this.notionDatabaseId,
      notionTasksDatabaseId:
          notionTasksDatabaseId ?? this.notionTasksDatabaseId,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      avatarEmoji: avatarEmoji ?? this.avatarEmoji,
      friendQuestCode: friendQuestCode ?? this.friendQuestCode,
      friendQuestPartner: friendQuestPartner ?? this.friendQuestPartner,
      friendQuestTargetHours: friendQuestTargetHours ?? this.friendQuestTargetHours,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      pinHash: pinHash ?? this.pinHash,
      e2eeEnabled: e2eeEnabled ?? this.e2eeEnabled,
      e2eePassphrase: e2eePassphrase ?? this.e2eePassphrase,
      themeColorKey: themeColorKey ?? this.themeColorKey,
      mascotAccessory: mascotAccessory ?? this.mascotAccessory,
      lastCloudSyncAt: lastCloudSyncAt ?? this.lastCloudSyncAt,
      journalEnabled: journalEnabled ?? this.journalEnabled,
      habitsEnabled: habitsEnabled ?? this.habitsEnabled,
      insightsEnabled: insightsEnabled ?? this.insightsEnabled,
      streaksEnabled: streaksEnabled ?? this.streaksEnabled,
      goalsEnabled: goalsEnabled ?? this.goalsEnabled,
      eisenhowerEnabled: eisenhowerEnabled ?? this.eisenhowerEnabled,
      bottomTabOrder: bottomTabOrder ?? this.bottomTabOrder,
      hiddenBottomTabs: hiddenBottomTabs ?? this.hiddenBottomTabs,
    );
  }

  Map<String, dynamic> toJson() => {
        'reminderMode': reminderMode.name,
        'notificationSoundKey': notificationSoundKey,
        'overlayCheckinEnabled': overlayCheckinEnabled,
        'startHour': startHour,
        'endHour': endHour,
        'hourlyEnabled': hourlyEnabled,
        'recapEnabled': recapEnabled,
        'recapHour': recapHour,
        'goalDeadlineReminderEnabled': goalDeadlineReminderEnabled,
        'goalDeadlineHour': goalDeadlineHour,
        'goalDeadlineLeadDays': goalDeadlineLeadDays,
        'goalReviewIntervals': goalReviewIntervals,
        'checkinIntervalHours': checkinIntervalHours,
        'smartDndEnabled': smartDndEnabled,
        'autoPushToCalendar': autoPushToCalendar,
        'focusMinutes': focusMinutes,
        'shortBreakMinutes': shortBreakMinutes,
        'longBreakMinutes': longBreakMinutes,
        'pomodoroRounds': pomodoroRounds,
        'overtimeEnabled': overtimeEnabled,
        'darkMode': darkMode,
        'hapticsEnabled': hapticsEnabled,
        'soundsEnabled': soundsEnabled,
        'flipToFocusEnabled': flipToFocusEnabled,
        'doubleTapToAmoled': doubleTapToAmoled,
        'closeToTray': closeToTray,
        'launchAtStartup': launchAtStartup,
        'miniModeStyle': miniModeStyle,
        'trayCountdown': trayCountdown,
        'hardModeDefault': hardModeDefault,
        'foregroundTimerServiceEnabled': foregroundTimerServiceEnabled,
        'tourDone': tourDone,
        'supabaseUrl': supabaseUrl,
        'supabaseAnonKey': supabaseAnonKey,
        'syncUserId': syncUserId,
        'displayName': displayName,
        'streakFreezes': streakFreezes,
        'totalPomodoros': totalPomodoros,
        'pomodoroMigrated': pomodoroMigrated,
        'bonusXp': bonusXp,
        'spentXp': spentXp,
        'ownedShopItems': ownedShopItems,
        'notionToken': notionToken,
        'notionDatabaseId': notionDatabaseId,
        'notionTasksDatabaseId': notionTasksDatabaseId,
        'onboardingDone': onboardingDone,
        'avatarEmoji': avatarEmoji,
        'friendQuestCode': friendQuestCode,
        'friendQuestPartner': friendQuestPartner,
        'friendQuestTargetHours': friendQuestTargetHours,
        'appLockEnabled': appLockEnabled,
        'pinHash': pinHash,
        'e2eeEnabled': e2eeEnabled,
        'e2eePassphrase': e2eePassphrase,
        'themeColorKey': themeColorKey,
        'mascotAccessory': mascotAccessory,
        'lastCloudSyncAt': lastCloudSyncAt,
        'journalEnabled': journalEnabled,
        'habitsEnabled': habitsEnabled,
        'insightsEnabled': insightsEnabled,
        'streaksEnabled': streaksEnabled,
        'goalsEnabled': goalsEnabled,
        'eisenhowerEnabled': eisenhowerEnabled,
        'bottomTabOrder': bottomTabOrder,
        'hiddenBottomTabs': hiddenBottomTabs,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        reminderMode: json['reminderMode'] == 'notification'
            ? ReminderMode.notification
            : ReminderMode.alarm,
        notificationSoundKey: (json['notificationSoundKey'] as String?) ?? 'saaty_bell',
        overlayCheckinEnabled: json['overlayCheckinEnabled'] as bool? ?? false,
        startHour: (json['startHour'] as num?)?.toInt() ?? 8,
        endHour: (json['endHour'] as num?)?.toInt() ?? 23,
        hourlyEnabled: json['hourlyEnabled'] as bool? ?? true,
        recapEnabled: json['recapEnabled'] as bool? ?? false,
        recapHour: ((json['recapHour'] as num?)?.toInt() ?? 21).clamp(0, 23),
        goalDeadlineReminderEnabled:
            json['goalDeadlineReminderEnabled'] as bool? ?? true,
        goalDeadlineHour:
            ((json['goalDeadlineHour'] as num?)?.toInt() ?? 9).clamp(0, 23),
        goalDeadlineLeadDays:
            ((json['goalDeadlineLeadDays'] as num?)?.toInt() ?? 0).clamp(0, 30),
        goalReviewIntervals: normalizeReviewIntervals(
          (json['goalReviewIntervals'] as List?)?.whereType<num>().map(
                (n) => n.toInt(),
              ) ??
              defaultReviewIntervals,
        ),
        checkinIntervalHours: normalizeCheckinInterval(
          (json['checkinIntervalHours'] as num?)?.toInt() ?? 1,
        ),
        smartDndEnabled: json['smartDndEnabled'] as bool? ?? true,
        autoPushToCalendar: json['autoPushToCalendar'] as bool? ?? false,
        focusMinutes: (json['focusMinutes'] as num?)?.toInt() ?? 50,
        shortBreakMinutes: (json['shortBreakMinutes'] as num?)?.toInt() ?? 5,
        longBreakMinutes: (json['longBreakMinutes'] as num?)?.toInt() ?? 15,
        pomodoroRounds: ((json['pomodoroRounds'] as num?)?.toInt() ?? 4).clamp(1, 8),
        overtimeEnabled: json['overtimeEnabled'] as bool? ?? true,
        darkMode: json['darkMode'] as bool? ?? false,
        hapticsEnabled: json['hapticsEnabled'] as bool? ?? true,
        soundsEnabled: json['soundsEnabled'] as bool? ?? true,
        flipToFocusEnabled: json['flipToFocusEnabled'] as bool? ?? false,
        doubleTapToAmoled: json['doubleTapToAmoled'] as bool? ?? true,
        closeToTray: json['closeToTray'] as bool? ?? true,
        launchAtStartup: json['launchAtStartup'] as bool? ?? false,
        miniModeStyle: json['miniModeStyle'] as String? ?? 'card',
        trayCountdown: json['trayCountdown'] as bool? ?? true,
        hardModeDefault: json['hardModeDefault'] as bool? ?? false,
        foregroundTimerServiceEnabled:
            json['foregroundTimerServiceEnabled'] as bool? ?? false,
        tourDone: json['tourDone'] as bool? ?? false,
        supabaseUrl: json['supabaseUrl'] as String? ?? kDefaultSupabaseUrl,
        supabaseAnonKey: json['supabaseAnonKey'] as String? ??
            kDefaultSupabaseAnonKey,
        syncUserId: json['syncUserId'] as String? ?? 'default_user',
        displayName: json['displayName'] as String? ?? 'أنت',
        streakFreezes: (json['streakFreezes'] as num?)?.toInt() ?? 2,
        totalPomodoros: (json['totalPomodoros'] as num?)?.toInt() ?? 0,
        pomodoroMigrated: json['pomodoroMigrated'] as bool? ?? false,
        bonusXp: (json['bonusXp'] as num?)?.toInt() ?? 0,
        spentXp: (json['spentXp'] as num?)?.toInt() ?? 0,
        ownedShopItems: (json['ownedShopItems'] is List)
            ? (json['ownedShopItems'] as List).whereType<String>().toList()
            : const [],
        notionToken: json['notionToken'] as String? ?? '',
        notionDatabaseId: json['notionDatabaseId'] as String? ?? '',
        notionTasksDatabaseId: json['notionTasksDatabaseId'] as String? ?? '',
        onboardingDone: json['onboardingDone'] as bool? ?? false,
        avatarEmoji: json['avatarEmoji'] as String? ?? '🔥',
        friendQuestCode: json['friendQuestCode'] as String? ?? 'SAATY-2027',
        friendQuestPartner: json['friendQuestPartner'] as String? ?? '',
        friendQuestTargetHours: (json['friendQuestTargetHours'] as num?)?.toInt() ?? 12,
        appLockEnabled: json['appLockEnabled'] as bool? ?? false,
        pinHash: json['pinHash'] as String? ?? '',
        e2eeEnabled: json['e2eeEnabled'] as bool? ?? false,
        e2eePassphrase: json['e2eePassphrase'] as String? ?? '',
        themeColorKey: json['themeColorKey'] as String? ?? 'teal',
        mascotAccessory: json['mascotAccessory'] as String? ?? '',
        lastCloudSyncAt: (json['lastCloudSyncAt'] as num?)?.toInt() ?? 0,
        journalEnabled: json['journalEnabled'] as bool? ?? true,
        habitsEnabled: json['habitsEnabled'] as bool? ?? true,
        insightsEnabled: json['insightsEnabled'] as bool? ?? true,
        streaksEnabled: json['streaksEnabled'] as bool? ?? true,
        goalsEnabled: json['goalsEnabled'] as bool? ?? true,
        eisenhowerEnabled: json['eisenhowerEnabled'] as bool? ?? false,
        bottomTabOrder: (json['bottomTabOrder'] is List)
            ? (json['bottomTabOrder'] as List).whereType<String>().toList()
            : const [],
        hiddenBottomTabs: (json['hiddenBottomTabs'] is List)
            ? (json['hiddenBottomTabs'] as List).whereType<String>().toList()
            : const [],
      );

  String encode() => jsonEncode(toJson());
}

/// A stored date key, or null when there is nothing there.
///
/// An empty string is not a date: a completion the app never recorded must not
/// read as "completed on the empty day" and start a repeat rule from it.
String? dateKeyOrNull(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String formatDateKey(DateTime dt) => dateKeyOfLocalDay(dt);

String formatMinutesOfDayArabic(int totalMinutes) {
  final wrapped = ((totalMinutes % (24 * 60)) + (24 * 60)) % (24 * 60);
  final h = wrapped ~/ 60;
  final m = wrapped % 60;
  final suffix = h >= 12 ? 'م' : 'ص';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.toString().padLeft(2, '0')} $suffix';
}

String formatHourArabic(int hour24) => formatMinutesOfDayArabic(hour24 * 60);

const List<String> kArabicWeekdayNames = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

const List<String> kArabicWeekdayNamesBare = [
  'اثنين',
  'ثلاثاء',
  'أربعاء',
  'خميس',
  'جمعة',
  'سبت',
  'أحد',
];

const List<String> kArabicMonthNames = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// A day key the way the check-in sheet names a day: "اليوم", "أمس", or
/// "الخميس 24 ديسمبر" for anything older.
///
/// An entry is filed under the day it happened, which can be the day before the
/// moment it is saved, so the sheet has to say which day that is.
String formatDayKeyArabic(String dateKey, {DateTime? at}) {
  final now = at ?? DateTime.now();
  if (dateKey == formatDateKey(now)) return 'اليوم';
  if (dateKey == formatDateKey(now.subtract(const Duration(days: 1)))) {
    return 'أمس';
  }
  final parsed = DateTime.tryParse(dateKey);
  if (parsed == null) return dateKey;
  final weekday = kArabicWeekdayNames[(parsed.weekday - 1).clamp(0, 6)];
  final month = kArabicMonthNames[(parsed.month - 1).clamp(0, 11)];
  return '$weekday ${parsed.day} $month';
}

/// Allowed reminder/journal interval hours.
const List<int> kCheckinIntervalOptions = [1, 2, 3, 4, 6];

int normalizeCheckinInterval(int value) =>
    kCheckinIntervalOptions.contains(value) ? value : 1;

/// Start hours of the day slots (e.g. 8, 10, 12 ... for a 2 hour step).
List<int> buildDaySlotStarts(int startHour, int endHour, int interval) {
  final step = normalizeCheckinInterval(interval);
  final slots = <int>[];
  for (int h = startHour; h <= endHour; h += step) {
    slots.add(h);
  }
  if (slots.isEmpty) slots.add(startHour);
  return slots;
}

/// Start hour of the slot that contains [hour].
int slotStartForHour(int hour, int startHour, int interval) {
  final step = normalizeCheckinInterval(interval);
  final diff = hour - startHour;
  if (diff <= 0) return startHour;
  return startHour + (diff ~/ step) * step;
}

/// Start hour of the slot that contains [hour], for a real timestamp.
///
/// Unlike [slotStartForHour] this never folds an hour that falls outside the
/// configured day window up to [startHour]: a session that really ended at
/// 12:30 AM belongs to hour 0, not to the 8 AM slot.
int slotStartForHourOfTimestamp(int hour, int startHour, int interval) {
  if (hour < startHour) return hour;
  return slotStartForHour(hour, startHour, interval);
}

/// Minutes left in the slot that starts at [slotStart] and spans [interval]
/// hours, measured from [minuteOfDay] (0-1439). Never returns less than one.
int minutesLeftInSlot(int slotStart, int interval, int minuteOfDay) {
  final step = normalizeCheckinInterval(interval);
  final left = (slotStart + step) * 60 - minuteOfDay;
  return left < 1 ? 1 : left;
}

int expectedSlotsPerDay(int startHour, int endHour, int interval) =>
    buildDaySlotStarts(startHour, endHour, interval).length;

String formatSlotRangeArabic(int startHour, int interval) {
  if (interval <= 1) return formatHourArabic(startHour);
  final end = (startHour + interval) % 24;
  return '${formatHourArabic(startHour)} – ${formatHourArabic(end)}';
}

class HealthLog {
  final String date; // YYYY-MM-DD (primary key)
  /// Hours slept, or null when the user did not log sleep that day. A day with
  /// no sleep logged must not read as a 7-hour night.
  final double? sleepHours;
  final int steps;
  final int activityMinutes;
  final int updatedAt;

  HealthLog({
    required this.date,
    this.sleepHours,
    required this.steps,
    required this.activityMinutes,
    int? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  Map<String, dynamic> toDbMap() => {
        'date': date,
        'sleep_hours': sleepHours,
        'steps': steps,
        'activity_minutes': activityMinutes,
        'updated_at': updatedAt,
      };

  Map<String, dynamic> toCloudJson({String? userId}) => {
        'date': date,
        if (userId != null) 'user_id': userId,
        'sleep_hours': sleepHours,
        'steps': steps,
        'activity_minutes': activityMinutes,
        'updated_at': updatedAt,
      };

  factory HealthLog.fromDbMap(Map<String, dynamic> map) => HealthLog(
        date: map['date'] as String,
        sleepHours: (map['sleep_hours'] as num?)?.toDouble(),
        steps: (map['steps'] as num?)?.toInt() ?? 0,
        activityMinutes: (map['activity_minutes'] as num?)?.toInt() ?? 0,
        updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
      );
}


/// A habit the user defined and the app only witnesses: «رياضة 3 مرات في
/// الأسبوع», «قراءة كل يوم».
///
/// It is not a goal (no hours, no deadline) and not a daily quest (the user
/// writes it, the app does not). Ticking it is a real day of activity for
/// السلسلة, and it earns a small fixed XP per habit per day (#103).
class Habit {
  final String id;
  final String name;
  final String? emoji;

  /// How many days of the week count as done: 1..7.
  final int targetPerWeek;

  /// The order the user sees, lowest first.
  final int position;

  /// When the habit was archived: still stored, hidden from the week view.
  final int? archivedAt;

  /// Last-write-wins stamp for cloud sync, and the tombstone marker.
  final int updatedAt;
  final int? deletedAt;

  Habit({
    required this.id,
    required this.name,
    this.emoji,
    int targetPerWeek = 7,
    this.position = 0,
    this.archivedAt,
    int? updatedAt,
    this.deletedAt,
  })  : targetPerWeek = targetPerWeek.clamp(1, 7),
        updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  bool get isDeleted => deletedAt != null;

  bool get isArchived => archivedAt != null;

  /// Visible in the tracker: not archived and not tombstoned.
  bool get isActive => !isDeleted && !isArchived;

  Habit copyWith({
    String? id,
    String? name,
    String? emoji,
    bool clearEmoji = false,
    int? targetPerWeek,
    int? position,
    int? archivedAt,
    bool clearArchivedAt = false,
    int? updatedAt,
    int? deletedAt,
  }) {
    return Habit(
      id: id ?? this.id,
      name: name ?? this.name,
      emoji: clearEmoji ? null : (emoji ?? this.emoji),
      targetPerWeek: targetPerWeek ?? this.targetPerWeek,
      position: position ?? this.position,
      archivedAt:
          clearArchivedAt ? null : (archivedAt ?? this.archivedAt),
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'target_per_week': targetPerWeek,
        'position': position,
        'archived_at': archivedAt,
        'created_at': updatedAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };

  factory Habit.fromDbMap(Map<String, dynamic> map) => Habit(
        id: map['id'] as String,
        name: map['name'] as String? ?? '',
        emoji: map['emoji'] as String?,
        targetPerWeek: (map['target_per_week'] as num?)?.toInt() ?? 7,
        position: (map['position'] as num?)?.toInt() ?? 0,
        archivedAt: (map['archived_at'] as num?)?.toInt(),
        updatedAt: (map['updated_at'] as num?)?.toInt() ??
            (map['created_at'] as num?)?.toInt() ??
            0,
        deletedAt: (map['deleted_at'] as num?)?.toInt(),
      );
}

/// One ticked day for one habit. The id is `<habitId>_<yyyy-mm-dd>`, so the
/// primary key *is* the "one day cannot be ticked twice" rule and a re-tick is
/// an upsert rather than a second row.
class HabitCheckin {
  final String id;
  final String habitId;
  final String date; // YYYY-MM-DD
  final int updatedAt;
  final int? deletedAt;

  HabitCheckin({
    required this.id,
    required this.habitId,
    required this.date,
    int? updatedAt,
    this.deletedAt,
  }) : updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  /// The row a tick writes.
  factory HabitCheckin.forDay({
    required String habitId,
    required String date,
    int? updatedAt,
  }) =>
      HabitCheckin(
        id: checkinIdFor(habitId, date),
        habitId: habitId,
        date: date,
        updatedAt: updatedAt,
      );

  static String checkinIdFor(String habitId, String date) => '${habitId}_$date';

  bool get isDeleted => deletedAt != null;

  HabitCheckin copyWith({
    String? id,
    String? habitId,
    String? date,
    int? updatedAt,
    int? deletedAt,
  }) =>
      HabitCheckin(
        id: id ?? this.id,
        habitId: habitId ?? this.habitId,
        date: date ?? this.date,
        updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
        deletedAt: deletedAt ?? this.deletedAt,
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'habit_id': habitId,
        'date': date,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };

  factory HabitCheckin.fromDbMap(Map<String, dynamic> map) => HabitCheckin(
        id: map['id'] as String,
        habitId: map['habit_id'] as String? ?? '',
        date: map['date'] as String? ?? '',
        updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
        deletedAt: (map['deleted_at'] as num?)?.toInt(),
      );
}

/// One habit's current week: the seven Monday-first days, which are ticked, and
/// the progress against the weekly target.
class HabitWeek {
  final Habit habit;

  /// Monday-first, exactly the way [StreakService] computes its week.
  final List<HabitDay> days;

  const HabitWeek({required this.habit, required this.days});

  int get doneCount => days.where((d) => d.done).length;

  int get target => habit.targetPerWeek;

  /// Met at the target-th tick on any days of the week; a target is a weekly
  /// goal, not a schedule, so there is no "required today" state.
  bool get isMet => doneCount >= target;

  /// «3 من 4» for the card's progress line.
  String get progressLabel => '$doneCount من $target';

  bool get isMetToday => isMet && days.any((d) => d.isToday && d.done);

  static const List<String> weekdayShortLabels = [
    'اثن',
    'ثلا',
    'أرب',
    'خمي',
    'جمع',
    'سبت',
    'أحد',
  ];
}

/// One cell of a [HabitWeek].
class HabitDay {
  final String dateKey;
  final bool done;
  final bool isToday;
  final bool isFuture;

  const HabitDay({
    required this.dateKey,
    required this.done,
    this.isToday = false,
    this.isFuture = false,
  });
}

/// Builds the Monday-first week of [habit] that contains [now], from the
/// check-in rows this device holds.
///
/// Pure, so the tracker, the tests and any future widget read the week the same
/// way. A ticked row whose date falls outside the week is ignored; a tombstoned
/// row is not a tick.
HabitWeek buildHabitWeek({
  required Habit habit,
  required List<HabitCheckin> checkins,
  DateTime? now,
}) {
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final todayKey = formatDateKey(today);
  final weekStart = mondayOfLocalWeek(today);
  final done = <String>{
    for (final c in checkins)
      if (c.habitId == habit.id && !c.isDeleted) c.date,
  };
  final days = <HabitDay>[];
  for (var i = 0; i < 7; i++) {
    final day = addLocalDays(weekStart, i);
    final key = formatDateKey(day);
    days.add(
      HabitDay(
        dateKey: key,
        done: done.contains(key),
        isToday: key == todayKey,
        isFuture: day.isAfter(today),
      ),
    );
  }
  return HabitWeek(habit: habit, days: days);
}
