import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/app_models.dart';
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

  Future<void> initialize({
    void Function(int hour)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(int hour, String replyText)? onInlineReply,
  }) async {
    onOpenCheckinRequested = onOpenCheckin;
    onOpenRecapRequested = onOpenRecap;
    onInlineReplySaved = onInlineReply;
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

  NotificationDetails _buildDetails(ReminderMode mode) {
    final isAlarm = mode == ReminderMode.alarm;
    final androidDetails = AndroidNotificationDetails(
      isAlarm ? 'saaty_alarm_channel_v2' : 'saaty_notif_channel_v2',
      isAlarm ? 'منبّه ساعتي كل ساعة' : 'إشعارات ساعتي الهادئة',
      channelDescription: isAlarm
          ? 'منبّه بصوت واضح مع رد سريع لتسجيل إنجاز الساعة الماضية'
          : 'إشعار هادئ مع رد سريع لتسجيل الساعة بدون فتح التطبيق',
      importance: isAlarm ? Importance.max : Importance.defaultImportance,
      priority: isAlarm ? Priority.max : Priority.defaultPriority,
      fullScreenIntent: false,
      category: isAlarm
          ? AndroidNotificationCategory.alarm
          : AndroidNotificationCategory.reminder,
      audioAttributesUsage: isAlarm
          ? AudioAttributesUsage.alarm
          : AudioAttributesUsage.notification,
      playSound: true,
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

  String _reminderTitleFor(int interval) {
    if (interval == 1) return 'مرّت ساعة — ماذا أنجزت؟';
    if (interval == 2) return 'مرّت ساعتين — ماذا أنجزت؟';
    return 'مرّت $interval ساعات — سجّل إنجازك';
  }

  Future<void> scheduleHourlyReminders(
    AppSettings settings, {
    Set<int> busyHours = const {},
    DateTime? muteUntil,
  }) async {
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
      final details = _buildDetails(settings.reminderMode);
      final quietWindows = await QuietWindowService.instance.load();
      final title = _reminderTitleFor(interval);

      int id = 100;
      if (settings.hourlyEnabled)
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
        // The reminder at [h] asks about the slot that started [interval]
        // hours before it (clamped to the day start).
        final slotStart = (h - interval >= settings.startHour)
            ? h - interval
            : settings.startHour;
        // Schedule one repeating alarm per weekday so quiet windows can mute
        // only the chosen days.
        for (int wd = 1; wd <= 7; wd++) {
          if (quietWindows.any((w) => w.blocksSlot(wd, h))) continue;
          var targetLocal = _nextWeekdayHour(nowLocal, wd, h);
          // If muted (user is active in-app or running a Pomodoro), push this
          // slot to next week so today's interruption is silently skipped while
          // later slots today and future weeks stay intact.
          if (muteUntil != null && targetLocal.isBefore(muteUntil)) {
            targetLocal = targetLocal.add(const Duration(days: 7));
          }
          // Convert phone's real local wall-clock time to exact UTC TZDateTime
          final scheduled = tz.TZDateTime.from(targetLocal, tz.UTC);
          try {
            await _plugin.zonedSchedule(
              id++,
              settings.reminderMode == ReminderMode.alarm
                  ? '⏰ $title'
                  : '📝 $title',
              'رد مباشرة من الإشعار أو اضغط لفتح جورنال ساعتي.',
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

      // Evening recap: one calm notification per day at the chosen hour.
      if (settings.recapEnabled) {
        final recapDetails = _buildDetails(ReminderMode.notification);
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

  Future<void> showTestRecap() async {
    if (!_initialized) {
      await initialize();
    }
    try {
      await _plugin.show(
        998,
        RecapService.title,
        RecapService.genericBody,
        _buildDetails(ReminderMode.notification),
        payload: kDailyRecapPayload,
      );
    } catch (e, st) {
      logError('showTestRecap', e, st);
    }
  }

  Future<void> showTestReminder(ReminderMode mode) async {
    if (!_initialized) {
      await initialize();
    }
    try {
      final prevHour =
          (DateTime.now().hour - 1) < 0 ? 23 : DateTime.now().hour - 1;
      await _plugin.show(
        999,
        mode == ReminderMode.alarm
            ? '⏰ تجربة منبّه ساعتي!'
            : '📝 تجربة إشعار ساعتي (مع رد سريع)',
        'اسحب الإشعار للأسفل واضغط "سجّل بسرعة" للكتابة مباشرة بدون فتح التطبيق!',
        _buildDetails(mode),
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
  }) async {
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

      const androidDetails = AndroidNotificationDetails(
        'saaty_pomodoro_channel_v1',
        'تنبيهات مؤقت البومودورو',
        channelDescription: 'تنبيه عند انتهاء جلسة التركيز أو الاستراحة',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        playSound: true,
        enableVibration: true,
      );
      const details = NotificationDetails(android: androidDetails);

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
    try {
      await _plugin.cancel(_pomodoroOngoingNotifId);
    } catch (e, st) {
      logError('cancelOngoingPomodoroCountdown', e, st);
    }
  }

  Future<void> cancelPomodoroEnd() async {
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
  }) async {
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
      const androidDetails = AndroidNotificationDetails(
        'saaty_streak_risk_v1',
        'تنبيه حماية السلسلة',
        channelDescription: 'تذكير مسائي عندما تكون سلسلتك اليومية في خطر',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        playSound: true,
        enableVibration: true,
      );
      await _plugin.zonedSchedule(
        _streakRiskNotifId,
        '🔥 سلسلتك ($currentStreak أيام) في خطر!',
        'سجّل ساعة واحدة أو جلسة تركيز قبل منتصف الليل للحفاظ على سلسلتك.',
        tz.TZDateTime.from(target, tz.UTC),
        const NotificationDetails(android: androidDetails),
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
