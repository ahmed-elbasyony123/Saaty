import '../models/app_models.dart';
import 'goal_deadline.dart';
import 'quiet_window_service.dart';

/// The kinds of reminder the [ReminderScheduler] decides about.
///
/// Each kind carries its own slot key, so the recap and the 9:00 PM streak
/// warning cannot overwrite the hourly key and re-open an hour that already
/// fired.
enum ReminderKind {
  /// The hourly (or every-N-hours) journal check-in prompt.
  hourlyCheckin('hourly'),

  /// The evening recap prompt at `AppSettings.recapHour`.
  eveningRecap('recap'),

  /// The 9:00 PM "your streak is at risk" prompt.
  streakRisk('streak'),

  /// A goal's deadline day (and, when a lead is configured, the days before
  /// it). One reminder per goal per date, so the dedupe key is per goal rather
  /// than per kind (#99).
  goalDeadline('goal');

  const ReminderKind(this.id);

  /// Stable id used inside the persisted slot key.
  final String id;
}

/// Live streak state, read at the moment a reminder is evaluated.
class StreakRiskSnapshot {
  const StreakRiskSnapshot({
    required this.currentStreak,
    required this.hasActivityToday,
  });

  final int currentStreak;
  final bool hasActivityToday;
}

/// A reminder that is due right now.
class ReminderFire {
  const ReminderFire({
    required this.kind,
    required this.slotStart,
    required this.slotKey,
    required this.hour,
    this.intervalHours = 1,
    this.streakDays = 0,
    this.goalId,
    this.goalTitle = '',
    this.goalPercentDone = 0,
    this.goalHoursLeft = 0,
    this.goalDeadlineKey,
    this.goalDaysLeft = 0,
  });

  final ReminderKind kind;

  /// Wall-clock instant the slot starts at, in device-local time.
  final DateTime slotStart;

  /// Stable wall-clock key of the slot: `<kind>:<yyyy-mm-dd>T<hh>`.
  ///
  /// It carries the date and the hour only, so the second pass over a repeated
  /// hour (DST fall-back) maps to the same key and cannot fire twice, while the
  /// same hour on the next day is a different key and fires again.
  final String slotKey;

  /// Slot start hour (0..23); the check-in is logged against this hour.
  final int hour;

  /// Slot width in hours, used by the copy ("مرّت ساعتين").
  final int intervalHours;

  /// Streak length; only set for [ReminderKind.streakRisk].
  final int streakDays;

  /// Goal the deadline belongs to; only set for [ReminderKind.goalDeadline].
  final String? goalId;

  /// Goal title, progress and hours still needed, carried on the fire so the
  /// copy never has to look the goal up again.
  final String goalTitle;
  final int goalPercentDone;
  final int goalHoursLeft;

  /// The deadline as a `yyyy-mm-dd` calendar date.
  final String? goalDeadlineKey;

  /// 0 on the deadline day, greater for a lead reminder.
  final int goalDaysLeft;

  /// Dedupe key of this goal reminder: `<goalId>:<yyyy-mm-dd>`.
  ///
  /// Keyed by goal and date rather than by kind, so two goals due the same day
  /// both fire and editing a deadline cannot be silenced by the old date.
  String get goalDeadlineKeyOfFire =>
      '${goalId ?? ''}:${formatDateKey(slotStart)}';
}

/// Everything the scheduler reads for one evaluation.
///
/// Rebuild it for every tick: quiet windows, calendar busy hours, mute-until
/// and the streak snapshot all change while the app is running.
class ReminderInputs {
  const ReminderInputs({
    required this.settings,
    required this.readStreakRisk,
    this.readGoalDeadlines = _noGoalDeadlines,
    this.busyHours = const {},
    this.quietWindows = const [],
    this.muteUntil,
    this.lastFiredSlotKeys = const {},
    this.lastFiredGoalDeadlineKeys = const {},
  });

  final AppSettings settings;

  /// Read live at evaluation time, never from a snapshot taken at launch: the
  /// 9:00 PM warning must not fire after the user has logged activity.
  final StreakRiskSnapshot Function() readStreakRisk;

  /// The goals still owed a deadline reminder, read live on every tick for the
  /// same reason: finishing a goal at 08:59 must mean no 09:00 reminder.
  final List<GoalDeadlineFacts> Function() readGoalDeadlines;

  /// Hours covered by today's calendar events.
  final Set<int> busyHours;

  final List<QuietWindow> quietWindows;

  /// Reminders stay silent until this instant.
  final DateTime? muteUntil;

  /// Last slot key fired per kind, as persisted on this device.
  final Map<ReminderKind, String> lastFiredSlotKeys;

  /// Goal-deadline keys (`<goalId>:<yyyy-mm-dd>`) already fired on this
  /// device. A separate set because one key per kind cannot say *which* goal
  /// fired, and two goals due the same day must both fire.
  final Set<String> lastFiredGoalDeadlineKeys;
}

/// The default goal reader: no goals, so the kind never fires.
List<GoalDeadlineFacts> _noGoalDeadlines() => const [];

/// What the scheduler decided, and the dedupe state to persist.
class ReminderDecision {
  const ReminderDecision({
    required this.lastFiredSlotKeys,
    this.lastFiredGoalDeadlineKeys = const {},
    this.fire,
  });

  /// The full dedupe state after this evaluation. Persist it whenever it
  /// differs from the state that went in.
  final Map<ReminderKind, String> lastFiredSlotKeys;

  /// The full goal-deadline dedupe state after this evaluation, already pruned
  /// to dates that are not behind today.
  final Set<String> lastFiredGoalDeadlineKeys;

  /// The one reminder to show now, or `null` when nothing is due.
  final ReminderFire? fire;

  bool get hasFire => fire != null;
}

typedef ReminderClock = DateTime Function();

/// Decides which reminder, if any, is due at a given wall-clock instant.
///
/// Pure: no timers, no plugins, no storage. It is driven by [ReminderRunner],
/// which supplies a clock, the device-local dedupe state and the transport.
///
/// The rules, in order:
/// * A slot is a wall-clock instant, not an elapsed interval: the 9:00 slot is
///   09:00 local on that date however late the tick lands, so a clock jump or a
///   suspended machine cannot shift the schedule.
/// * Only the most recent slot is ever considered. A machine that slept through
///   four slots fires once, for the slot that just passed, instead of replaying
///   the backlog.
/// * A slot older than the catch-up grace is dropped, not shown late: waking at
///   00:30 must not raise yesterday's 11:00 PM check-in.
/// * Suppressed and dropped slots are marked fired without being shown, so they
///   can never arrive late after the mute or the quiet window ends.
/// * At most one reminder is shown per evaluation; the others due in the same
///   instant are consumed. Streak risk outranks a goal deadline, which
///   outranks the recap, which outranks the hourly check-in.
/// * A goal deadline is one reminder per goal per date, so two goals due the
///   same day are two reminders: the second one fires on the next evaluation
///   instead of being swallowed by the first.
class ReminderScheduler {
  ReminderScheduler({
    ReminderClock? clock,
    this.catchUpGrace = const Duration(minutes: 60),
    this.streakRiskHour = 21,
  }) : _clock = clock ?? DateTime.now;

  final ReminderClock _clock;

  /// How late a slot may be and still fire.
  final Duration catchUpGrace;

  /// Local hour of the evening streak-risk reminder.
  final int streakRiskHour;

  /// Current wall-clock time as the scheduler sees it.
  DateTime now() => _clock();

  /// Decides what to fire at [at] (default: the injected clock).
  ///
  /// [grace] overrides [catchUpGrace] for this evaluation; the runner uses a
  /// tight grace on its first tick so a fresh launch does not replay the hour
  /// the user just missed while Saaty was closed.
  ReminderDecision evaluate(
    ReminderInputs inputs, {
    DateTime? at,
    Duration? grace,
  }) {
    final moment = at ?? _clock();
    final effectiveGrace = grace ?? catchUpGrace;
    final keys = Map<ReminderKind, String>.from(inputs.lastFiredSlotKeys);
    final goalKeys = <String>{...inputs.lastFiredGoalDeadlineKeys};
    final ready = <ReminderFire>[];

    void consider(ReminderFire? candidate) {
      if (candidate == null) return;
      if (keys[candidate.kind] == candidate.slotKey) return;
      final late = moment.difference(candidate.slotStart);
      if (late.isNegative) return;
      if (_isBehindLastFired(keys[candidate.kind], candidate) ||
          _isStale(candidate, moment, effectiveGrace, hardGrace: grace != null) ||
          _isSuppressed(candidate, inputs, moment)) {
        // Consume without showing: a slot is never replayed later.
        keys[candidate.kind] = candidate.slotKey;
        return;
      }
      ready.add(candidate);
    }

    final settings = inputs.settings;
    if (settings.journalEnabled && settings.hourlyEnabled) {
      consider(_hourlySlot(moment, settings));
    }
    if (settings.recapEnabled) {
      consider(_dailySlot(moment, settings.recapHour, ReminderKind.eveningRecap));
    }
    consider(_streakRiskSlot(moment, inputs));
    if (settings.goalDeadlineReminderEnabled) {
      _considerGoalDeadlines(
        moment,
        inputs,
        grace: effectiveGrace,
        hardGrace: grace != null,
        ready: ready,
        goalKeys: goalKeys,
      );
    }

    if (ready.isEmpty) {
      return ReminderDecision(
        lastFiredSlotKeys: keys,
        lastFiredGoalDeadlineKeys: _pruneGoalKeys(goalKeys, moment),
      );
    }

    ready.sort((a, b) => _priority(a.kind).compareTo(_priority(b.kind)));
    final fire = ready.first;
    for (final other in ready.skip(1)) {
      // Other goals due at the same instant are *not* consumed: each goal gets
      // its own reminder, and the next tick picks up the one after this. Only
      // one reminder is ever shown per evaluation.
      if (other.kind == ReminderKind.goalDeadline) continue;
      keys[other.kind] = other.slotKey;
    }
    keys[fire.kind] = fire.slotKey;
    if (fire.kind == ReminderKind.goalDeadline) {
      goalKeys.add(fire.goalDeadlineKeyOfFire);
    }
    return ReminderDecision(
      lastFiredSlotKeys: keys,
      lastFiredGoalDeadlineKeys: _pruneGoalKeys(goalKeys, moment),
      fire: fire,
    );
  }

  // --- Goal deadlines -------------------------------------------------------

  /// Collects the deadline reminder of every goal that is due at [moment].
  ///
  /// The goal list is read live through [ReminderInputs.readGoalDeadlines], and
  /// the deadline is a calendar date: the slot is that date at
  /// `AppSettings.goalDeadlineHour`, and a goal due today is due all day, not
  /// overdue from 00:01 (#99).
  void _considerGoalDeadlines(
    DateTime moment,
    ReminderInputs inputs, {
    required Duration grace,
    required bool hardGrace,
    required List<ReminderFire> ready,
    required Set<String> goalKeys,
  }) {
    final settings = inputs.settings;
    final hour = settings.goalDeadlineHour.clamp(0, 23);
    final leadDays = settings.goalDeadlineLeadDays.clamp(0, 30);
    for (final goal in inputs.readGoalDeadlines()) {
      final deadline = deadlineDate(goal.deadlineKey);
      if (deadline == null) continue;
      final slots = <({DateTime slotStart, int daysLeft})>[
        if (leadDays > 0)
          (
            slotStart: DateTime(
              deadline.year,
              deadline.month,
              deadline.day - leadDays,
              hour,
            ),
            daysLeft: leadDays,
          ),
        (
          slotStart: DateTime(deadline.year, deadline.month, deadline.day, hour),
          daysLeft: 0,
        ),
      ];
      for (final slot in slots) {
        final key = '${goal.goalId}:${formatDateKey(slot.slotStart)}';
        if (goalKeys.contains(key)) continue;
        if (moment.isBefore(slot.slotStart)) continue;
        final candidate = ReminderFire(
          kind: ReminderKind.goalDeadline,
          slotStart: slot.slotStart,
          slotKey: '${ReminderKind.goalDeadline.id}:${goal.goalId}:'
              '${formatDateKey(slot.slotStart)}T'
              '${slot.slotStart.hour.toString().padLeft(2, '0')}',
          hour: slot.slotStart.hour,
          goalId: goal.goalId,
          goalTitle: goal.title,
          goalPercentDone: goal.percentDone,
          goalHoursLeft: goal.hoursLeft,
          goalDeadlineKey: goal.deadlineKey,
          goalDaysLeft: slot.daysLeft,
        );
        if (_isStale(candidate, moment, grace, hardGrace: hardGrace) ||
            _isSuppressed(candidate, inputs, moment)) {
          // Consumed without showing: a missed or muted deadline reminder is
          // never replayed hours later.
          goalKeys.add(key);
          continue;
        }
        ready.add(candidate);
      }
    }
  }

  /// Drops goal keys whose date is behind the day of [moment], so the
  /// persisted set cannot grow without bound.
  Set<String> _pruneGoalKeys(Set<String> goalKeys, DateTime moment) {
    if (goalKeys.isEmpty) return goalKeys;
    final today = formatDateKey(moment);
    final kept = <String>{};
    for (final key in goalKeys) {
      final separator = key.lastIndexOf(':');
      final date = separator < 0 ? '' : key.substring(separator + 1);
      if (date.compareTo(today) >= 0) kept.add(key);
    }
    return kept;
  }

  // --- Slot calculation -----------------------------------------------------

  /// The slot that contains [moment] inside the configured day window.
  ReminderFire? _hourlySlot(DateTime moment, AppSettings settings) {
    final startHour = settings.startHour.clamp(0, 23);
    final endHour = settings.endHour.clamp(0, 23);
    final lastHour = endHour < startHour ? startHour : endHour;
    if (moment.hour < startHour) return null;
    final step = normalizeCheckinInterval(settings.checkinIntervalHours);
    final capped = moment.hour > lastHour ? lastHour : moment.hour;
    final slotHour = startHour + ((capped - startHour) ~/ step) * step;
    final slotStart = DateTime(moment.year, moment.month, moment.day, slotHour);
    // A wall clock that does not exist (spring-forward gap) has no slot; the
    // next existing slot fires normally.
    if (slotStart.hour != slotHour) return null;
    return ReminderFire(
      kind: ReminderKind.hourlyCheckin,
      slotStart: slotStart,
      slotKey: _slotKey(ReminderKind.hourlyCheckin, slotStart),
      hour: slotHour,
      intervalHours: step,
    );
  }

  /// The most recent [hour] o'clock slot at or before [moment].
  ReminderFire? _dailySlot(DateTime moment, int hour, ReminderKind kind) {
    final h = hour.clamp(0, 23);
    var slotStart = DateTime(moment.year, moment.month, moment.day, h);
    if (slotStart.isAfter(moment)) {
      slotStart = DateTime(moment.year, moment.month, moment.day - 1, h);
    }
    if (slotStart.hour != h) return null;
    return ReminderFire(
      kind: kind,
      slotStart: slotStart,
      slotKey: _slotKey(kind, slotStart),
      hour: h,
    );
  }

  ReminderFire? _streakRiskSlot(DateTime moment, ReminderInputs inputs) {
    final slot = _dailySlot(moment, streakRiskHour, ReminderKind.streakRisk);
    if (slot == null) return null;
    final risk = inputs.readStreakRisk();
    if (risk.hasActivityToday || risk.currentStreak <= 0) return null;
    return ReminderFire(
      kind: slot.kind,
      slotStart: slot.slotStart,
      slotKey: slot.slotKey,
      hour: slot.hour,
      streakDays: risk.currentStreak,
    );
  }

  String _slotKey(ReminderKind kind, DateTime slotStart) {
    final hour = slotStart.hour.toString().padLeft(2, '0');
    return '${kind.id}:${formatDateKey(slotStart)}T$hour';
  }

  // --- Suppression ----------------------------------------------------------

  bool _isSuppressed(ReminderFire fire, ReminderInputs inputs, DateTime moment) {
    final muteUntil = inputs.muteUntil;
    if (muteUntil != null && moment.isBefore(muteUntil)) return true;
    for (final window in inputs.quietWindows) {
      if (window.covers(fire.slotStart) || window.covers(moment)) return true;
    }
    if (fire.kind == ReminderKind.hourlyCheckin &&
        inputs.settings.smartDndEnabled) {
      for (int offset = 0; offset < fire.intervalHours; offset++) {
        if (inputs.busyHours.contains((fire.hour + offset) % 24)) return true;
      }
    }
    return false;
  }

  /// True when [candidate] is too old to show.
  ///
  /// A slot stays current for its whole width, so a machine that slept through
  /// the start of a three-hour slot still gets that slot's reminder on wake.
  /// Once the slot's window has closed the flat [catchUpGrace] applies, which
  /// is what keeps an 8 PM slot from ringing at 11 PM. A `hardGrace` (the cold
  /// start) caps lateness regardless of the window.
  bool _isStale(
    ReminderFire candidate,
    DateTime moment,
    Duration grace, {
    required bool hardGrace,
  }) {
    if (!hardGrace) {
      final windowEnd =
          candidate.slotStart.add(Duration(hours: candidate.intervalHours));
      if (moment.isBefore(windowEnd)) return false;
    }
    return moment.difference(candidate.slotStart) > grace;
  }

  /// True when the wall clock moved backwards and [candidate] is an earlier
  /// hour than one already fired on the same date.
  ///
  /// A westbound timezone change can put the clock back before a slot that
  /// already fired today; that slot must not fire a second time.
  bool _isBehindLastFired(String? lastKey, ReminderFire candidate) {
    final last = _parseSlotKey(lastKey);
    if (last == null) return false;
    if (last.date != formatDateKey(candidate.slotStart)) return false;
    return candidate.hour < last.hour;
  }

  ({String date, int hour})? _parseSlotKey(String? key) {
    if (key == null) return null;
    final separator = key.indexOf(':');
    if (separator < 0) return null;
    final body = key.substring(separator + 1);
    final marker = body.indexOf('T');
    if (marker <= 0 || marker + 1 >= body.length) return null;
    final hour = int.tryParse(body.substring(marker + 1));
    if (hour == null || hour < 0 || hour > 23) return null;
    return (date: body.substring(0, marker), hour: hour);
  }

  int _priority(ReminderKind kind) => switch (kind) {
        ReminderKind.streakRisk => 0,
        ReminderKind.goalDeadline => 1,
        ReminderKind.eveningRecap => 2,
        ReminderKind.hourlyCheckin => 3,
      };
}
