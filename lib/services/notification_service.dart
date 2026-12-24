import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/app_models.dart';
import '../platform/platform.dart';
import 'ai_autopilot_service.dart';
import 'app_log.dart';
import 'database_service.dart';
import 'pomodoro_service.dart';
import 'quiet_window_service.dart';
import 'recap_service.dart';
import 'widget_service.dart';

const String kQuickReplyActionId = 'quick_reply_hour';
const String kDailyRecapPayload = 'daily_recap';
const String kPomodoroDonePayload = 'pomodoro_done';
const String kStreakRiskPayload = 'streak_risk';

/// Supported custom Android notification sound keys (matching res/raw/*.wav).
const List<({String key, String label, String subtitle})> kNotificationSoundOptions = [
  (key: 'saaty_bell', label: 'جرس ساعو 🔔', subtitle: 'نغمة دافئة ومبهجة مثل دوولينجو'),
  (key: 'saaty_chime', label: 'رنين كريستال ✨', subtitle: 'نغمة سريعة ومشرقة تشد الانتباه'),
  (key: 'saaty_soft', label: 'قطرة هادئة 🌿', subtitle: 'نغمة كاليمبا ناعمة وغير مزعجة'),
  (key: 'default', label: 'صوت النظام 🔊', subtitle: 'نغمة الإشعارات الافتراضية للهاتف'),
];

String normalizeNotificationSoundKey(String? raw) {
  const valid = {'saaty_bell', 'saaty_chime', 'saaty_soft', 'default'};
  if (raw != null && valid.contains(raw)) return raw;
  return 'saaty_bell';
}

@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    if (response.actionId == kQuickReplyActionId &&
        (response.input?.trim().isNotEmpty ?? false)) {
      final hour = _parseHourFromPayload(response.payload);
      final replyText = response.input!.trim();
      final auto = AiAutoPilotService.classifyText(replyText, <Goal>[]);
      final entry = JournalEntry(
        id: 'e_${DateTime.now().millisecondsSinceEpoch}',
        date: formatDateKey(DateTime.now()),
        hour: hour,
        text: replyText,
        category: auto.category,
        mood: auto.mood,
      );
      await DatabaseService.instance.upsertEntry(entry);
      final all = await DatabaseService.instance.getAllEntries();
      await WidgetService.updateHomeWidget(entries: all, focusMinutesToday: 0, preserveFocusWidget: true);
    }
  } catch (e, st) {
    logError('notificationTapBackground', e, st);
  }
}

int _parseHourFromPayload(String? payload) {
  if (payload != null && payload.startsWith('hourly_checkin:')) {
    final parsed = int.tryParse(payload.split(':').last);
    if (parsed != null && parsed >= 0 && parsed <= 23) return parsed;
  }
  final h = DateTime.now().hour;
  return h == 0 ? 23 : h - 1;
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  void Function(int hour)? onOpenCheckinRequested;
  void Function()? onOpenRecapRequested;
  Future<void> Function(int hour, String replyText)? onInlineReplySaved;

  static const List<({String title, String body})> _morningMessages = [
    (
      title: 'صباح النشاط! ☀️ بدأت يومك بإيه؟',
      body: 'سجّل أول إنجاز في 5 ثواني وخلّي ساعو فرحان بيك.',
    ),
    (
      title: 'ساعو بيصبّح عليك ☕ عملت إيه الساعة دي؟',
      body: 'رد من الإشعار مباشرة بدون ما تفتح التطبيق!',
    ),
    (
      title: 'بداية قوية ليومك 🚀 إيه أول خطوة خلصتها؟',
      body: 'توثيق أول ساعات الصبح بيضاعف التزامك باقي اليوم.',
    ),
    (
      title: 'ساعة عدّت من الصبح ⏱ طمنّي على إنجازك',
      body: 'حتى لو خطوة صغيرة.. سجّلها دلوقتي في ساعتي.',
    ),
  ];

  static const List<({String title, String body})> _middayMessages = [
    (
      title: 'نص اليوم جيه! ⚡ أنجزت إيه في الساعة اللي فاتت؟',
      body: 'اضغط "سجّل بسرعة" واكتب سطر واحد بس.',
    ),
    (
      title: 'ساعو بيطمن عليك 👀 ماشي على الخطة؟',
      body: 'وقفة 5 ثواني تسجّل فيها وقتك وتكمل بتركيز.',
    ),
    (
      title: 'استراحة سريعة مع ساعو 🍅 خلصت إيه دلوقتي؟',
      body: 'كل ساعة بتسجلها بتقرّبك من هدفك خطوة.',
    ),
    (
      title: 'إيه الأخبار يا بطل؟ 💪 سجّل الساعة اللي فاتت',
      body: 'رد من الإشعار مباشرة وهيتحفظ تلقائياً في يومياتك.',
    ),
  ];

  static const List<({String title, String body})> _afternoonMessages = [
    (
      title: 'لسه في وقت تبدع! 🔥 عملت إيه آخر ساعة؟',
      body: 'سلسلتك مستمرة بيك.. اكتب إنجازك في ثانية.',
    ),
    (
      title: 'ساعو ماسك الساعة ⏰ فين إنجاز الفترة دي؟',
      body: 'سواء شغل أو مذاكرة أو راحة — سجّلها عشان يومك يكتمل.',
    ),
    (
      title: 'كمّل بنفس الحماس 🎯 إيه اللي أنجزته دلوقتي؟',
      body: 'اسحب الإشعار واضغط "سجّل بسرعة" بدون ما تسيب شغلك.',
    ),
    (
      title: 'ساعة كمان عدّت! ✨ خلّي يومك متوثّق صح',
      body: 'ساعو بيحسبلك نقاط XP مع كل ساعة بتسجلها.',
    ),
  ];

  static const List<({String title, String body})> _eveningMessages = [
    (
      title: 'مساء الإنجاز 🌙 قفّلت إيه في الساعة اللي فاتت؟',
      body: 'سجّل آخر خطواتك عشان ملخص اليوم يطلع مظبوط.',
    ),
    (
      title: 'قبل ما اليوم يخلص ✨ ساعو مستني تحديثك!',
      body: 'سطر واحد يحفظ مجهودك ويحمي سلسلتك اليومية 🔥',
    ),
    (
      title: 'ختامها مسك 🏆 أنجزت إيه الفترة دي؟',
      body: 'رد مباشرة من الإشعار وكمّل يومك براحتك.',
    ),
    (
      title: 'ساعو بيسألك آخر سؤال 📝 عملت إيه دلوقتي؟',
      body: 'كل دقيقة بتفرق.. وثّق ساعتك في ثانيتين.',
    ),
  ];

  ({String title, String body}) _pickVariedMessage({
    required int hour,
    required int weekday,
    required int interval,
    required ReminderMode mode,
  }) {
    final List<({String title, String body})> pool;
    if (hour >= 5 && hour < 12) {
      pool = _morningMessages;
    } else if (hour >= 12 && hour < 17) {
      pool = _middayMessages;
    } else if (hour >= 17 && hour < 21) {
      pool = _afternoonMessages;
    } else {
      pool = _eveningMessages;
    }
    final picked = pool[(hour + weekday * 3) % pool.length];
    final prefix = mode == ReminderMode.alarm ? '⏰ ' : '📝 ';
    if (interval > 1) {
      final span = interval == 2 ? 'ساعتين' : '$interval ساعات';
      return (
        title: '$prefix${picked.title}',
        body: 'مرّت $span — ${picked.body}',
      );
    }
    return (title: '$prefix${picked.title}', body: picked.body);
  }

  Future<void> initialize({
    void Function(int hour)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(int hour, String replyText)? onInlineReply,
  }) async {
    onOpenCheckinRequested = onOpenCheckin;
    onOpenRecapRequested = onOpenRecap;
    onInlineReplySaved = onInlineReply;
    if (!AppDependencies.current.capabilities.isAndroid) {
      await AppDependencies.current.notifications.initialize(
        onOpenCheckin: onOpenCheckin,
        onOpenRecap: onOpenRecap,
        onInlineReply: onInlineReply,
      );
      return;
    }
    try {
      tz.initializeTimeZones();

      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);

      await _plugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) async {
          if (response.payload == kDailyRecapPayload) {
            onOpenRecapRequested?.call();
            return;
          }
          if (response.payload == kPomodoroDonePayload) {
            return;
          }
          final hour = _parseHourFromPayload(response.payload);
          if (response.actionId == kQuickReplyActionId &&
              (response.input?.trim().isNotEmpty ?? false)) {
            await onInlineReplySaved?.call(hour, response.input!.trim());
          } else {
            onOpenCheckinRequested?.call(hour);
          }
        },
        onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
      );

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      try {
        await androidImpl?.requestNotificationsPermission();
      } catch (e, st) {
        logError('requestNotificationsPermission', e, st);
      }
      _initialized = true;
    } catch (e, st) {
      logError('notificationInit', e, st);
      _initialized = false;
    }
  }

  NotificationDetails _buildDetails(
    ReminderMode mode, {
    String soundKey = 'saaty_bell',
  }) {
    final isAlarm = mode == ReminderMode.alarm;
    final cleanSound = normalizeNotificationSoundKey(soundKey);
    final customSound = cleanSound == 'default'
        ? null
        : RawResourceAndroidNotificationSound(cleanSound);
    final channelId = isAlarm
        ? 'saaty_alarm_${cleanSound}_v3'
        : 'saaty_notif_${cleanSound}_v3';
    final androidDetails = AndroidNotificationDetails(
      channelId,
      isAlarm ? 'منبّه ساعتي ($cleanSound)' : 'إشعارات ساعتي ($cleanSound)',
      channelDescription: isAlarm
          ? 'منبّه بصوت ساعتي المخصص مع رد سريع لتسجيل إنجاز الساعة'
          : 'إشعار لطيف بصوت ساعتي المخصص مع رد سريع بدون فتح التطبيق',
      importance: isAlarm ? Importance.max : Importance.high,
      priority: isAlarm ? Priority.max : Priority.high,
      fullScreenIntent: false,
      category: isAlarm
          ? AndroidNotificationCategory.alarm
          : AndroidNotificationCategory.reminder,
      audioAttributesUsage: isAlarm
          ? AudioAttributesUsage.alarm
          : AudioAttributesUsage.notification,
      playSound: true,
      sound: customSound,
      enableVibration: true,
      actions: const <AndroidNotificationAction>[
        AndroidNotificationAction(
          kQuickReplyActionId,
          'سجّل بسرعة',
          allowGeneratedReplies: true,
          showsUserInterface: false,
          inputs: <AndroidNotificationActionInput>[
            AndroidNotificationActionInput(
              label: 'ماذا عملت في الساعة الماضية؟',
            ),
          ],
        ),
      ],
    );
    return NotificationDetails(android: androidDetails);
  }

  Future<void> scheduleHourlyReminders(
    AppSettings settings, {
    Set<int> busyHours = const {},
    DateTime? muteUntil,
  }) async {
    if (!AppDependencies.current.capabilities.isAndroid) return;
    if (!_initialized) return;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final p in pending) {
        if (p.id != _pomodoroDoneNotifId &&
            p.id != _pomodoroOngoingNotifId &&
            p.id != _streakRiskNotifId) {
          await _plugin.cancel(p.id);
        }
      }
      final interval = normalizeCheckinInterval(settings.checkinIntervalHours);

      // Check if exact alarms are allowed on Android 12+; fall back safely to inexact if not.
      AndroidScheduleMode scheduleMode =
          AndroidScheduleMode.inexactAllowWhileIdle;
      try {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final canExact = await androidImpl?.canScheduleExactNotifications();
        if (canExact == true) {
          scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
        }
      } catch (e, st) {
        logError('canScheduleExact', e, st);
      }

      final nowLocal = DateTime.now();
      final details = _buildDetails(
        settings.reminderMode,
        soundKey: settings.notificationSoundKey,
      );
      final quietWindows = await QuietWindowService.instance.load();

      int id = 100;
      // The Journal module owns the hourly check-in: switching it off stops the
      // reminder even when the hourly toggle is still on.
      if (settings.journalEnabled && settings.hourlyEnabled) {
        for (int h = settings.startHour; h <= settings.endHour; h += interval) {
          if (settings.smartDndEnabled) {
            var busy = false;
            for (int x = h; x < h + interval && x <= settings.endHour; x++) {
              if (busyHours.contains(x)) {
                busy = true;
                break;
              }
            }
            if (busy) continue;
          }
          final slotStart = (h - interval >= settings.startHour)
              ? h - interval
              : settings.startHour;
          for (int wd = 1; wd <= 7; wd++) {
            if (quietWindows.any((w) => w.blocksSlot(wd, h))) continue;
            var targetLocal = _nextWeekdayHour(nowLocal, wd, h);
            if (muteUntil != null && targetLocal.isBefore(muteUntil)) {
              targetLocal = targetLocal.add(const Duration(days: 7));
            }
            final scheduled = tz.TZDateTime.from(targetLocal, tz.UTC);
            final msg = _pickVariedMessage(
              hour: h,
              weekday: wd,
              interval: interval,
              mode: settings.reminderMode,
            );
            try {
              await _plugin.zonedSchedule(
                id++,
                msg.title,
                msg.body,
                scheduled,
                details,
                androidScheduleMode: scheduleMode,
                uiLocalNotificationDateInterpretation:
                    UILocalNotificationDateInterpretation.absoluteTime,
                matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
                payload: 'hourly_checkin:$slotStart',
              );
            } catch (e, st) {
              logError('scheduleHourlyReminders', e, st);
            }
          }
        }
      }

      // Evening recap: one calm notification per day at the chosen hour.
      if (settings.recapEnabled) {
        final recapDetails = _buildDetails(
          ReminderMode.notification,
          soundKey: settings.notificationSoundKey,
        );
        final recapHour = settings.recapHour.clamp(0, 23);
        for (int wd = 1; wd <= 7; wd++) {
          if (quietWindows.any((w) => w.blocksSlot(wd, recapHour))) continue;
          final targetLocal = _nextWeekdayHour(nowLocal, wd, recapHour);
          final scheduled = tz.TZDateTime.from(targetLocal, tz.UTC);
          try {
            await _plugin.zonedSchedule(
              500 + wd,
              RecapService.title,
              RecapService.genericBody,
              scheduled,
              recapDetails,
              androidScheduleMode: scheduleMode,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
              payload: kDailyRecapPayload,
            );
          } catch (e, st) {
            logError('scheduleDailyRecap', e, st);
          }
        }
      }
    } catch (e, st) {
      logError('scheduleHourlyReminders', e, st);
    }
  }

  /// Next future date/time whose weekday is [weekday] (1..7) at [hour]:00.
  DateTime _nextWeekdayHour(DateTime now, int weekday, int hour) {
    var target = DateTime(now.year, now.month, now.day, hour, 0);
    final delta = (weekday - now.weekday + 7) % 7;
    target = target.add(Duration(days: delta));
    if (!target.isAfter(now)) target = target.add(const Duration(days: 7));
    return target;
  }

  Future<void> showTestRecap({String soundKey = 'saaty_bell'}) async {
    if (!AppDependencies.current.capabilities.isAndroid) return;
    if (!_initialized) {
      await initialize();
    }
    try {
      await _plugin.show(
        998,
        RecapService.title,
        RecapService.genericBody,
        _buildDetails(ReminderMode.notification, soundKey: soundKey),
        payload: kDailyRecapPayload,
      );
    } catch (e, st) {
      logError('showTestRecap', e, st);
    }
  }

  Future<void> showTestReminder(
    ReminderMode mode, {
    String soundKey = 'saaty_bell',
  }) async {
    if (!AppDependencies.current.capabilities.isAndroid) return;
    if (!_initialized) {
      await initialize();
    }
    try {
      final now = DateTime.now();
      final prevHour = (now.hour - 1) < 0 ? 23 : now.hour - 1;
      final msg = _pickVariedMessage(
        hour: now.hour,
        weekday: (now.second % 7) + 1,
        interval: 1,
        mode: mode,
      );
      await _plugin.show(
        999,
        msg.title,
        msg.body,
        _buildDetails(mode, soundKey: soundKey),
        payload: 'hourly_checkin:$prevHour',
      );
    } catch (e, st) {
      logError('showTestReminder', e, st);
    }
  }

  static const int _pomodoroDoneNotifId = 901;
  static const int _pomodoroOngoingNotifId = 902;
  static const int _streakRiskNotifId = 903;

  /// Schedules a local notification for when the active Pomodoro phase finishes
  /// so the user is alerted even while the screen is off or locked.
  Future<void> schedulePomodoroEnd({
    required DateTime endTime,
    required PomodoroPhase phase,
    String taskTitle = '',
    bool showOngoing = true,
    String soundKey = 'saaty_chime',
  }) async {
    if (!AppDependencies.current.capabilities.isAndroid) return;
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) return;
    if (!endTime.isAfter(DateTime.now())) return;
    try {
      AndroidScheduleMode scheduleMode =
          AndroidScheduleMode.inexactAllowWhileIdle;
      try {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final canExact = await androidImpl?.canScheduleExactNotifications();
        if (canExact == true) {
          scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
        }
      } catch (e, st) {
        logError('canScheduleExactPomodoro', e, st);
      }

      final cleanSound = normalizeNotificationSoundKey(soundKey);
      final customSound = cleanSound == 'default'
          ? null
          : RawResourceAndroidNotificationSound(cleanSound);

      final androidDetails = AndroidNotificationDetails(
        'saaty_pomodoro_${cleanSound}_v3',
        'تنبيهات مؤقت البومودورو',
        channelDescription: 'تنبيه عند انتهاء جلسة التركيز أو الاستراحة',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        playSound: true,
        sound: customSound,
        enableVibration: true,
      );
      final details = NotificationDetails(android: androidDetails);

      final isFocus = phase == PomodoroPhase.focus;
      final cleanTask = taskTitle.trim();
      final title = isFocus
          ? '🎉 انتهت جلسة التركيز!'
          : '⏰ انتهت الاستراحة!';
      final body = isFocus
          ? (cleanTask.isNotEmpty
              ? 'أحسنت في "$cleanTask" — افتح ساعتي لحفظ إنجازك وبدء الراحة.'
              : 'أحسنت! افتح ساعتي لحفظ إنجازك وبدء الراحة.')
          : 'جاهز لجلسة تركيز جديدة؟';

      final scheduled = tz.TZDateTime.from(endTime, tz.UTC);
      await _plugin.zonedSchedule(
        _pomodoroDoneNotifId,
        title,
        body,
        scheduled,
        details,
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: kPomodoroDonePayload,
      );
      if (showOngoing) {
        await showOngoingPomodoroCountdown(
          endTime: endTime,
          phase: phase,
          taskTitle: taskTitle,
        );
      } else {
        await cancelOngoingPomodoroCountdown();
      }
    } catch (e, st) {
      logError('schedulePomodoroEnd', e, st);
    }
  }

  /// Displays a live ticking chronometer countdown notification on the Android
  /// lock screen and status bar while a Pomodoro/Zen/Focus Room session runs.
  Future<void> showOngoingPomodoroCountdown({
    required DateTime endTime,
    required PomodoroPhase phase,
    String taskTitle = '',
  }) async {
    if (!AppDependencies.current.capabilities.isAndroid) return;
    if (!_initialized) return;
    final remainingMs =
        endTime.millisecondsSinceEpoch - DateTime.now().millisecondsSinceEpoch;
    if (remainingMs <= 0) return;
    try {
      final isFocus = phase == PomodoroPhase.focus;
      final cleanTask = taskTitle.trim();
      final title = isFocus
          ? (cleanTask.isNotEmpty ? '🍅 تركيز: $cleanTask' : '🍅 جلسة تركيز جارية')
          : '☕ استراحة جارية';
      final body = isFocus
          ? 'العدّاد يعمل في الخلفية — افتح ساعتي للمتابعة'
          : 'استعد للجلسة القادمة';

      final androidDetails = AndroidNotificationDetails(
        'saaty_pomodoro_live_v1',
        'العدّاد الحي للبومودورو',
        channelDescription: 'يعرض الوقت المتبقي للجلسة مباشرة على شاشة القفل',
        importance: Importance.low,
        priority: Priority.low,
        ongoing: true,
        autoCancel: false,
        onlyAlertOnce: true,
        silent: true,
        usesChronometer: true,
        chronometerCountDown: true,
        when: endTime.millisecondsSinceEpoch,
        showWhen: true,
        visibility: NotificationVisibility.public,
        category: AndroidNotificationCategory.progress,
        timeoutAfter: remainingMs,
      );
      await _plugin.show(
        _pomodoroOngoingNotifId,
        title,
        body,
        NotificationDetails(android: androidDetails),
        payload: kPomodoroDonePayload,
      );
    } catch (e, st) {
      logError('showOngoingPomodoroCountdown', e, st);
    }
  }

  Future<void> cancelOngoingPomodoroCountdown() async {
    if (!AppDependencies.current.capabilities.isAndroid) return;
    try {
      await _plugin.cancel(_pomodoroOngoingNotifId);
    } catch (e, st) {
      logError('cancelOngoingPomodoroCountdown', e, st);
    }
  }

  Future<void> cancelPomodoroEnd() async {
    if (!AppDependencies.current.capabilities.isAndroid) {
      await AppDependencies.current.notifications.cancel(_pomodoroDoneNotifId);
      await AppDependencies.current.notifications.cancel(_pomodoroOngoingNotifId);
      return;
    }
    try {
      await _plugin.cancel(_pomodoroDoneNotifId);
      await _plugin.cancel(_pomodoroOngoingNotifId);
    } catch (e, st) {
      logError('cancelPomodoroEnd', e, st);
    }
  }

  /// Schedules a 9:00 PM reminder when the user has an active streak but no
  /// logged activity today, and cancels it automatically once today is active.
  Future<void> syncStreakRiskReminder({
    required bool hasActivityToday,
    required int currentStreak,
    String soundKey = 'saaty_bell',
  }) async {
    if (!AppDependencies.current.capabilities.isAndroid) return;
    if (!_initialized) return;
    try {
      if (hasActivityToday || currentStreak <= 0) {
        await _plugin.cancel(_streakRiskNotifId);
        return;
      }
      final now = DateTime.now();
      final target = DateTime(now.year, now.month, now.day, 21, 0);
      if (!target.isAfter(now)) {
        return;
      }
      AndroidScheduleMode scheduleMode =
          AndroidScheduleMode.inexactAllowWhileIdle;
      try {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final canExact = await androidImpl?.canScheduleExactNotifications();
        if (canExact == true) {
          scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
        }
      } catch (e, st) {
        logError('canScheduleExactStreakRisk', e, st);
      }
      final cleanSound = normalizeNotificationSoundKey(soundKey);
      final customSound = cleanSound == 'default'
          ? null
          : RawResourceAndroidNotificationSound(cleanSound);
      final androidDetails = AndroidNotificationDetails(
        'saaty_streak_risk_${cleanSound}_v3',
        'تنبيه حماية السلسلة',
        channelDescription: 'تذكير مسائي عندما تكون سلسلتك اليومية في خطر',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        playSound: true,
        sound: customSound,
        enableVibration: true,
      );
      await _plugin.zonedSchedule(
        _streakRiskNotifId,
        '🔥 سلسلتك ($currentStreak أيام) في خطر!',
        'ساعو قلقان عليك! سجّل ساعة واحدة قبل منتصف الليل للحفاظ على سلسلتك.',
        tz.TZDateTime.from(target, tz.UTC),
        NotificationDetails(android: androidDetails),
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: kStreakRiskPayload,
      );
    } catch (e, st) {
      logError('syncStreakRiskReminder', e, st);
    }
  }
}
