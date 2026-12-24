import '../models/app_models.dart';
import 'reminder_scheduler.dart';
import 'reminder_sound.dart';

/// Notification action id and payloads shared by the Android channels and the
/// Windows toasts, so a quick reply is decoded the same way on both.
const String kQuickReplyActionId = 'quick_reply_hour';
const String kDailyRecapPayload = 'daily_recap';
const String kPomodoroDonePayload = 'pomodoro_done';
const String kStreakRiskPayload = 'streak_risk';
const String kHourlyCheckinPayloadPrefix = 'hourly_checkin:';

/// Payload that carries the hour a check-in belongs to.
String hourlyCheckinPayload(int hour) => '$kHourlyCheckinPayloadPrefix$hour';

/// Hour carried by an `hourly_checkin:<hour>` payload, or `null` when the
/// payload is something else or out of range.
int? tryParseCheckinHour(String? payload) {
  if (payload == null || !payload.startsWith(kHourlyCheckinPayloadPrefix)) {
    return null;
  }
  final parsed = int.tryParse(payload.split(':').last);
  if (parsed == null || parsed < 0 || parsed > 23) return null;
  return parsed;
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
    quickReplyHour:
        fire.kind == ReminderKind.eveningRecap ? null : fire.hour.clamp(0, 23),
    quickReplyInputId: kQuickReplyActionId,
    quickReplyButtonLabel: 'سجّل بسرعة',
    quickReplyPlaceholder: 'ماذا عملت في الساعة الماضية؟',
  );
}

String _payloadFor(ReminderFire fire) => switch (fire.kind) {
      ReminderKind.hourlyCheckin => hourlyCheckinPayload(fire.hour),
      ReminderKind.streakRisk => kStreakRiskPayload,
      ReminderKind.eveningRecap => kDailyRecapPayload,
    };
