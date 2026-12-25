import '../models/app_models.dart';
import 'goal_deadline.dart';
import 'reminder_scheduler.dart';
import 'reminder_sound.dart';

/// Notification action id and payloads shared by the Android channels and the
/// Windows toasts, so a quick reply is decoded the same way on both.
const String kQuickReplyActionId = 'quick_reply_hour';
const String kDailyRecapPayload = 'daily_recap';
const String kPomodoroDonePayload = 'pomodoro_done';
const String kStreakRiskPayload = 'streak_risk';
const String kHourlyCheckinPayloadPrefix = 'hourly_checkin:';

const String kWeekdayPayloadMarker = 'wd';

/// The day and hour a check-in reminder names.
///
/// A reminder names a time, and that time belongs to the day it names, not to
/// the day the user got round to tapping the notification. The day is resolved
/// once, where the payload is decoded, and travels on as a concrete date key,
/// so no later layer has to fall back to "today".
typedef CheckinTarget = ({String dateKey, int hour});

/// Payload for a reminder that is shown once, where the day it belongs to is
/// already known: `hourly_checkin:<yyyy-mm-dd>:<hour>`.
String hourlyCheckinPayload(int hour, String dateKey) =>
    '$kHourlyCheckinPayloadPrefix$dateKey:${hour.clamp(0, 23)}';

/// Payload for Android's weekly-repeating alarm: `hourly_checkin:wd<1-7>:<hour>`.
///
/// One payload is reused for every occurrence of that weekday and hour, so an
/// absolute date baked in at schedule time would be a week stale by the second
/// fire. The slot's weekday is its own day identity; [parseCheckinTarget]
/// resolves it to the most recent occurrence at or before the tap.
String weeklyHourlyCheckinPayload(int hour, int weekday) {
  final wd = weekday.clamp(1, 7);
  final h = hour.clamp(0, 23);
  return '$kHourlyCheckinPayloadPrefix$kWeekdayPayloadMarker$wd:$h';
}

/// The day and hour a payload names, or `null` when it is not a check-in
/// payload at all.
///
/// Three shapes are understood: an absolute day and hour, a weekday and hour
/// for a repeating alarm, and the hour-only payload that earlier builds
/// scheduled. An hour-only payload resolves to the most recent hour it could
/// have named, which is yesterday for an hour that has not come round yet.
CheckinTarget? parseCheckinTarget(String? payload, {DateTime? now}) {
  if (payload == null || !payload.startsWith(kHourlyCheckinPayloadPrefix)) {
    return null;
  }
  final at = now ?? DateTime.now();
  final parts = payload.substring(kHourlyCheckinPayloadPrefix.length).split(':');
  if (parts.length == 1) {
    final hour = _hourOrNull(parts[0]);
    if (hour == null) return null;
    return (dateKey: _mostRecentHourDateKey(hour, at), hour: hour);
  }
  final hour = _hourOrNull(parts[1]);
  if (hour == null) return null;
  final head = parts[0];
  if (head.startsWith(kWeekdayPayloadMarker)) {
    final weekday = int.tryParse(head.substring(kWeekdayPayloadMarker.length));
    if (weekday == null || weekday < 1 || weekday > 7) return null;
    return (dateKey: _mostRecentWeekdayDateKey(weekday, hour, at), hour: hour);
  }
  if (DateTime.tryParse(head) == null) return null;
  return (dateKey: head, hour: hour);
}

/// Hour carried by an `hourly_checkin:` payload, or `null` when the payload is
/// something else or out of range.
int? tryParseCheckinHour(String? payload) => parseCheckinTarget(payload)?.hour;

/// The check-in a notification with no usable payload opens: the hour that just
/// ended, on the day it ended.
CheckinTarget previousHourCheckinTarget({DateTime? now}) {
  final at = now ?? DateTime.now();
  final hour = at.hour == 0 ? 23 : at.hour - 1;
  return (dateKey: _mostRecentHourDateKey(hour, at), hour: hour);
}

int? _hourOrNull(String raw) {
  final hour = int.tryParse(raw);
  if (hour == null || hour < 0 || hour > 23) return null;
  return hour;
}

/// The day an hour-only slot belongs to: today when that hour has already come
/// round, otherwise the day before.
String _mostRecentHourDateKey(int hour, DateTime at) {
  final today = DateTime(at.year, at.month, at.day, hour);
  final day = today.isAfter(at)
      ? today.subtract(const Duration(days: 1))
      : today;
  return formatDateKey(day);
}

/// The day a weekday-and-hour slot belongs to: the most recent time that
/// weekday and hour came round at or before [at].
String _mostRecentWeekdayDateKey(int weekday, int hour, DateTime at) {
  var day = DateTime(at.year, at.month, at.day, hour);
  day = day.subtract(Duration(days: (at.weekday - weekday + 7) % 7));
  if (day.isAfter(at)) day = day.subtract(const Duration(days: 7));
  return formatDateKey(day);
}

/// How a reminder surfaces: a standard toast, or a persistent alarm toast.
enum ReminderToastScenario { standard, alarm }

/// Everything a platform needs in order to show one reminder, decided once in
/// pure Dart.
///
/// The Windows transport only translates this into a toast; it makes no
/// decisions of its own, which is what keeps the sound routing, the alarm vs
/// notification mapping and the quick-reply wiring testable off Windows.
class ReminderToastPlan {
  const ReminderToastPlan({
    required this.id,
    required this.kind,
    required this.slotKey,
    required this.title,
    required this.body,
    required this.payload,
    required this.soundKey,
    required this.soundAsset,
    required this.silent,
    required this.scenario,
    required this.persistent,
    required this.ringCount,
    required this.quickReplyHour,
    required this.quickReplyInputId,
    required this.quickReplyButtonLabel,
    required this.quickReplyPlaceholder,
  });

  /// Notification id, stable per kind so a newer reminder of the same kind
  /// replaces the older one instead of stacking.
  final int id;
  final ReminderKind kind;
  final String slotKey;
  final String title;
  final String body;
  final String payload;

  /// Normalized sound key (`saaty_bell`, `saaty_chime`, `saaty_soft` or
  /// `default`).
  final String soundKey;

  /// WAV asset to play from Dart, or `null` when the OS plays its own sound.
  final String? soundAsset;

  /// Whether the toast itself must be silent because Dart plays the sound.
  final bool silent;

  final ReminderToastScenario scenario;

  /// Whether the toast should stay on screen until dismissed.
  final bool persistent;

  /// 1 = single chime, 2 = the alarm's double ring.
  final int ringCount;

  /// Hour the inline reply logs against, or `null` when the toast has no
  /// quick reply (the evening recap).
  final int? quickReplyHour;

  final String quickReplyInputId;
  final String quickReplyButtonLabel;
  final String quickReplyPlaceholder;

  /// A plan for a one-off toast that is not driven by the scheduler (a test
  /// reminder, a Pomodoro completion), so the transport has a single path.
  factory ReminderToastPlan.adHoc({
    required int id,
    required String title,
    required String body,
    String? payload,
    String? soundKey,
    bool highPriority = false,
  }) {
    final key = normalizeNotificationSoundKey(soundKey);
    final asset = reminderSoundAsset(key);
    return ReminderToastPlan(
      id: id,
      kind: ReminderKind.hourlyCheckin,
      slotKey: 'ad-hoc:$id',
      title: title,
      body: body,
      payload: payload ?? '',
      soundKey: key,
      soundAsset: asset,
      silent: asset != null,
      scenario:
          highPriority ? ReminderToastScenario.alarm : ReminderToastScenario.standard,
      persistent: highPriority,
      ringCount: highPriority ? 2 : 1,
      quickReplyHour: null,
      quickReplyInputId: kQuickReplyActionId,
      quickReplyButtonLabel: 'سجّل بسرعة',
      quickReplyPlaceholder: 'ماذا عملت في الساعة الماضية؟',
    );
  }

  bool get highPriority => scenario == ReminderToastScenario.alarm;
  bool get hasQuickReply => quickReplyHour != null;
}

const Map<ReminderKind, int> _toastIds = {
  ReminderKind.hourlyCheckin: 1100,
  ReminderKind.eveningRecap: 1101,
  ReminderKind.streakRisk: 1102,
  ReminderKind.goalDeadline: 1103,
};

/// Builds the toast plan for [fire].
///
/// Sound routing follows the spec: `'default'` leaves the sound to the OS;
/// a custom key sends a silent toast and plays the WAV from Dart, independent
/// of the UI sound-effects toggle.
ReminderToastPlan buildReminderToastPlan({
  required ReminderFire fire,
  required AppSettings settings,
  required String title,
  required String body,
}) {
  final soundKey = normalizeNotificationSoundKey(settings.notificationSoundKey);
  final asset = reminderSoundAsset(soundKey);
  final alarm = settings.reminderMode == ReminderMode.alarm;
  return ReminderToastPlan(
    id: _toastIds[fire.kind] ?? 1100,
    kind: fire.kind,
    slotKey: fire.slotKey,
    title: title,
    body: body,
    payload: _payloadFor(fire),
    soundKey: soundKey,
    soundAsset: asset,
    silent: asset != null,
    scenario: alarm ? ReminderToastScenario.alarm : ReminderToastScenario.standard,
    persistent: alarm,
    ringCount: alarm ? 2 : 1,
    // A goal reminder is about a goal, not about the hour it arrives in: an
    // inline reply would log a journal hour the user did not ask for.
    quickReplyHour: fire.kind == ReminderKind.eveningRecap ||
            fire.kind == ReminderKind.goalDeadline
        ? null
        : fire.hour.clamp(0, 23),
    quickReplyInputId: kQuickReplyActionId,
    quickReplyButtonLabel: 'سجّل بسرعة',
    quickReplyPlaceholder: 'ماذا عملت في الساعة الماضية؟',
  );
}

String _payloadFor(ReminderFire fire) => switch (fire.kind) {
      // The fire carries the wall-clock slot it belongs to, so the payload
      // names that day rather than the day the plan happens to be built on.
      ReminderKind.hourlyCheckin =>
        hourlyCheckinPayload(fire.hour, formatDateKey(fire.slotStart)),
      ReminderKind.streakRisk => kStreakRiskPayload,
      ReminderKind.eveningRecap => kDailyRecapPayload,
      ReminderKind.goalDeadline =>
        '$kGoalDeadlinePayloadPrefix${fire.goalId ?? ''}:'
            '${fire.goalDeadlineKey ?? formatDateKey(fire.slotStart)}',
    };
