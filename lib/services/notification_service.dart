import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/app_models.dart';
import '../platform/platform.dart';
import '../platform/secure_secret_store.dart';
import 'ai_autopilot_service.dart';
import 'app_log.dart';
import 'database_service.dart';
import 'goal_deadline.dart';
import 'pomodoro_service.dart';
import 'quiet_window_service.dart';
import 'recap_service.dart';
import 'reminder_copy.dart';
import 'reminder_sound.dart';
import 'reminder_toast_plan.dart';
import 'settings_service.dart';
import 'widget_service.dart';

// Payloads, sound keys and the reminder wording live in pure files so the
// scheduler, the Windows toast plan and the tests can use them without the
// notification plugin; re-exported here because this is where the rest of
// the app imports them from.
export 'reminder_copy.dart' show pickReminderMessage, streakRiskMessage;
export 'reminder_sound.dart';
export 'reminder_toast_plan.dart';

@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    if (response.actionId == kQuickReplyActionId &&
        (response.input?.trim().isNotEmpty ?? false)) {
      final target = _checkinTargetFor(response.payload);
      final replyText = response.input!.trim();
      final auto = AiAutoPilotService.classifyText(replyText, <Goal>[]);
      final entry = JournalEntry(
        id: 'e_${DateTime.now().millisecondsSinceEpoch}',
        date: target.dateKey,
        hour: target.hour,
        text: replyText,
        category: auto.category,
        mood: auto.mood,
      );
      await DatabaseService.instance.upsertEntry(entry);
      final all = await DatabaseService.instance.getAllEntries();
      final savedSettings =
          await SettingsService(secrets: InMemorySecretStore()).loadSettings();
      await WidgetService.updateHomeWidget(
        entries: all,
        focusMinutesToday: 0,
        preserveFocusWidget: true,
        privacyLocked: savedSettings.appLockEnabled,
      );
    }
  } catch (e, st) {
    logError('notificationTapBackground', e, st);
  }
}

/// The day and hour a notification's payload names. A notification that
/// carries no check-in payload falls back to the hour that just ended, on the
/// day it ended.
CheckinTarget _checkinTargetFor(String? payload) =>
    parseCheckinTarget(payload) ?? previousHourCheckinTarget();

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  void Function(CheckinTarget target)? onOpenCheckinRequested;
  void Function()? onOpenRecapRequested;
  Future<void> Function(CheckinTarget target, String replyText)?
  onInlineReplySaved;

  Future<void> initialize({
    void Function(CheckinTarget target)? onOpenCheckin,
    void Function()? onOpenRecap,
    Future<void> Function(CheckinTarget target, String replyText)? onInlineReply,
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
          if (response.payload?.startsWith(kGoalDeadlinePayloadPrefix) ==
              true) {
            return;
          }
          final target = _checkinTargetFor(response.payload);
          if (response.actionId == kQuickReplyActionId &&
              (response.input?.trim().isNotEmpty ?? false)) {
            await onInlineReplySaved?.call(target, response.input!.trim());
          } else {
            onOpenCheckinRequested?.call(target);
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
    String groupKey = 'saaty_hourly_checkin',
    int? timeoutAfterMs = 55 * 60 * 1000,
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
      groupKey: groupKey,
      timeoutAfter: timeoutAfterMs,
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
            p.id != _streakRiskNotifId &&
            // The per-goal deadline notifications own their own ids and are
            // rescheduled by syncGoalDeadlineReminders, not here.
            !isGoalDeadlineNotificationId(p.id)) {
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
          var busyToday = false;
          if (settings.smartDndEnabled) {
            for (int x = h; x < h + interval && x <= settings.endHour; x++) {
              if (busyHours.contains(x)) {
                busyToday = true;
                break;
              }
            }
          }
          final slotStart = (h - interval >= settings.startHour)
              ? h - interval
              : settings.startHour;
          for (int wd = 1; wd <= 7; wd++) {
            // Google Calendar busy hours reflect today only, never other weekdays.
            if (busyToday && wd == nowLocal.weekday) continue;
            if (quietWindows.any((w) => w.blocksSlot(wd, h))) continue;
            var targetLocal = _nextWeekdayHour(nowLocal, wd, h);
            if (muteUntil != null && targetLocal.isBefore(muteUntil)) {
              targetLocal = targetLocal.add(const Duration(days: 7));
            }
            final scheduled = tz.TZDateTime.from(targetLocal, tz.UTC);
            final msg = pickReminderMessage(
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
                matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
                payload: weeklyHourlyCheckinPayload(slotStart, wd),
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
          groupKey: 'saaty_daily_recap',
          timeoutAfterMs: 6 * 60 * 60 * 1000,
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
    if (!AppDependencies.current.capabilities.isAndroid) {
      // Desktop previews the toast through the transport instead of the Android
      // plugin, so the settings screen's test button is not a silent no-op.
      await AppDependencies.current.notifications.show(
        id: 998,
        title: RecapService.title,
        body: RecapService.genericBody,
        payload: kDailyRecapPayload,
        soundKey: soundKey,
      );
      return;
    }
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
    if (!AppDependencies.current.capabilities.isAndroid) {
      final now = DateTime.now();
      final previousHour = now.subtract(const Duration(hours: 1));
      final msg = pickReminderMessage(
        hour: now.hour,
        weekday: (now.second % 7) + 1,
        interval: 1,
        mode: mode,
      );
      await AppDependencies.current.notifications.show(
        id: 999,
        title: msg.title,
        body: msg.body,
        payload: hourlyCheckinPayload(
          previousHour.hour,
          formatDateKey(previousHour),
        ),
        soundKey: soundKey,
        highPriority: mode == ReminderMode.alarm,
      );
      return;
    }
    if (!_initialized) {
      await initialize();
    }
    try {
      final now = DateTime.now();
      final previousHour = now.subtract(const Duration(hours: 1));
      final msg = pickReminderMessage(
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
        payload: hourlyCheckinPayload(
          previousHour.hour,
          formatDateKey(previousHour),
        ),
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
    int plannedMinutes = 0,
    bool overtime = false,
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
      // With overtime on, this instant is only the planned time running out:
      // the session is still going and there is nothing to save yet, so the
      // copy must not say either of those things.
      final planned = plannedMinutes > 0 ? plannedMinutes : 0;
      final overtimeFocus = overtime && isFocus;
      final title = overtimeFocus
          ? '⏱ خلصت الـ $planned دقيقة — لسه مكمل؟'
          : (isFocus ? '🎉 انتهت جلسة التركيز!' : '⏰ انتهت الاستراحة!');
      final body = overtimeFocus
          ? 'ساعتي بيكمّل معاك — الجلسة مش هتتسجل غير لما توقفها.'
          : (isFocus
              ? (cleanTask.isNotEmpty
                  ? 'أحسنت في "$cleanTask" — افتح ساعتي لحفظ إنجازك وبدء الراحة.'
                  : 'أحسنت! افتح ساعتي لحفظ إنجازك وبدء الراحة.')
              : 'جاهز لجلسة تركيز جديدة؟');

      final scheduled = tz.TZDateTime.from(endTime, tz.UTC);
      await _plugin.zonedSchedule(
        _pomodoroDoneNotifId,
        title,
        body,
        scheduled,
        details,
        androidScheduleMode: scheduleMode,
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

  /// Cancels every per-goal deadline notification and re-schedules the ones
  /// still ahead, the same shape as [syncStreakRiskReminder]: a fixed block of
  /// ids, cancelled as a block first so a deleted or completed goal cannot
  /// leave a zombie notification behind.
  Future<void> syncGoalDeadlineReminders({
    required List<GoalDeadlineFacts> goals,
    required int hour,
    required int leadDays,
    required bool enabled,
    String soundKey = 'saaty_bell',
  }) async {
    if (!AppDependencies.current.capabilities.isAndroid) return;
    if (!_initialized) return;
    try {
      for (var id = kGoalDeadlineNotificationIdBase;
          id < kGoalDeadlineNotificationIdBase + kGoalDeadlineNotificationIdCount;
          id++) {
        await _plugin.cancel(id);
      }
      if (!enabled) return;
      final plan = planGoalDeadlineNotifications(
        goals: goals,
        hour: hour,
        leadDays: leadDays,
        now: DateTime.now(),
      );
      if (plan.isEmpty) return;

      AndroidScheduleMode scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
      try {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final canExact = await androidImpl?.canScheduleExactNotifications();
        if (canExact == true) {
          scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
        }
      } catch (e, st) {
        logError('canScheduleExactGoalDeadline', e, st);
      }

      final cleanSound = normalizeNotificationSoundKey(soundKey);
      final customSound = cleanSound == 'default'
          ? null
          : RawResourceAndroidNotificationSound(cleanSound);
      final androidDetails = AndroidNotificationDetails(
        'saaty_goal_deadline_${cleanSound}_v1',
        'الموعد النهائي للأهداف',
        channelDescription: 'تذكير يوم تسليم الهدف وقبل الموعد بعدة أيام',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        playSound: true,
        sound: customSound,
        enableVibration: true,
      );
      for (final item in plan) {
        await _plugin.zonedSchedule(
          item.id,
          item.title,
          item.body,
          tz.TZDateTime.from(item.at, tz.UTC),
          NotificationDetails(android: androidDetails),
          androidScheduleMode: scheduleMode,
          payload: item.payload,
        );
      }
    } catch (e, st) {
      logError('syncGoalDeadlineReminders', e, st);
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
      final msg = streakRiskMessage(currentStreak);
      await _plugin.zonedSchedule(
        _streakRiskNotifId,
        msg.title,
        msg.body,
        tz.TZDateTime.from(target, tz.UTC),
        NotificationDetails(android: androidDetails),
        androidScheduleMode: scheduleMode,
        payload: kStreakRiskPayload,
      );
    } catch (e, st) {
      logError('syncStreakRiskReminder', e, st);
    }
  }
}
