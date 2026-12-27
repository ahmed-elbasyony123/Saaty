import 'package:home_widget/home_widget.dart';
import '../models/app_models.dart';
import '../platform/platform.dart';
import 'app_log.dart';
import 'focus_widget_state.dart';
import 'widget_face.dart';

class WidgetService {
  static Future<void> updateHomeWidget({
    required List<JournalEntry> entries,
    required int focusMinutesToday,
    int streakDays = 0,
    String currentTask = 'العمل على أهم مهمة اليوم',
    String currentSubtask = '',
    int focusMinutes = 50,
    int startHour = 8,
    int checkinIntervalHours = 1,
    bool isFocusingNow = false,
    bool preserveFocusWidget = false,
    bool privacyLocked = false,
  }) async {
    if (!AppDependencies.current.capabilities.supportsHomeWidgets) return;
    try {
      final now = DateTime.now();
      final today = formatDateKey(now);
      final todayEntries = entries.where((e) => e.date == today).toList()
        ..sort((a, b) => b.hour.compareTo(a.hour));

      final lastSummary = privacyLocked
          ? 'التطبيق مقفول — افتحه لعرض يومياتك'
          : (todayEntries.isNotEmpty
              ? '${formatHourArabic(todayEntries.first.hour)}: ${todayEntries.first.text}'
              : 'لم تسجّل أي ساعة اليوم بعد — اضغط للتسجيل');
      final interval = normalizeCheckinInterval(checkinIntervalHours);
      final currentSlot = slotStartForHour(now.hour, startHour, interval);
      var nextHour = currentSlot + interval;
      if (nextHour > 23) nextHour = startHour;

      // Dynamic mood-aware Saaty across all 3 widgets!
      final bool isLateNight = now.hour >= 23 || now.hour < 6;
      final String mood;
      final String moodText;
      final String daysWord = streakDays == 1 ? 'يوم' : 'أيام';

      if (isFocusingNow) {
        mood = 'focused';
        moodText = 'وضع التركيز شغّال — كمّل يا بطل ⚡';
      } else if (isLateNight) {
        mood = 'sleeping';
        moodText = todayEntries.isNotEmpty
            ? 'يوم رائع! ساعو بيستعد للنوم 😴'
            : 'وقت الراحة.. نتقابل بكرة بنشاط 🌙';
      } else if (focusMinutesToday >= 45 && todayEntries.isNotEmpty) {
        mood = 'focused';
        moodText = 'أداء ناري! $focusMinutesToday د تركيز اليوم ⚡';
      } else if (todayEntries.isNotEmpty) {
        mood = 'happy';
        moodText = streakDays > 0
            ? 'عاش! سلسلتك $streakDays $daysWord مستمرة 🔥'
            : 'عاش! سجّلت ${todayEntries.length} ساعات اليوم 🔥';
      } else if (streakDays > 0 && now.hour >= 14) {
        mood = 'worried';
        moodText = 'سلسلتك $streakDays $daysWord في خطر! سجّل دلوقتي ⏳';
      } else if (streakDays > 0) {
        mood = 'worried';
        moodText = 'حافظ على سلسلتك ($streakDays $daysWord) اليوم ⏳';
      } else if (entries.isNotEmpty || now.hour >= 13) {
        mood = 'sad';
        moodText = 'ساعو مستنيك.. سجّل أول ساعة اليوم!';
      } else {
        mood = 'happy';
        moodText = 'صباح النشاط! ابدأ سلسلتك الأولى 🔥';
      }

      // Focus widget prefers visor-Saaty when ready/focusing, sleeping at night, or worried when behind.
      final String focusMood = isLateNight
          ? 'sleeping'
          : (isFocusingNow || focusMinutesToday > 0 || todayEntries.isNotEmpty)
              ? 'focused'
              : (streakDays > 0 ? 'worried' : 'focused');

      // Streak widget highlights streak urgency & celebration directly.
      final String streakMood = isLateNight
          ? 'sleeping'
          : todayEntries.isNotEmpty
              ? 'happy'
              : (streakDays > 0 ? 'worried' : 'sad');

      await HomeWidget.saveWidgetData<String>('saaty_mood', mood);
      await HomeWidget.saveWidgetData<String>('saaty_focus_mood', focusMood);
      await HomeWidget.saveWidgetData<String>('saaty_streak_mood', streakMood);
      await HomeWidget.saveWidgetData<String>('saaty_mood_text', moodText);
      await HomeWidget.saveWidgetData<String>('saaty_streak', '🔥 $streakDays يوم');
      await HomeWidget.saveWidgetData<String>('saaty_streak_short', '🔥 $streakDays');
      await HomeWidget.saveWidgetData<String>('saaty_hours_short', '${todayEntries.length} ساعات اليوم');
      await HomeWidget.saveWidgetData<String>(
        'saaty_count',
        '${todayEntries.length} ساعات مسجّلة • $focusMinutesToday د تركيز',
      );
      await HomeWidget.saveWidgetData<String>('saaty_last_log', lastSummary);
      await HomeWidget.saveWidgetData<String>(
        'saaty_next_checkin',
        'التنبيه القادم: ${formatHourArabic(nextHour)}',
      );
      if (!preserveFocusWidget) {
        await HomeWidget.saveWidgetData<String>(
          'saaty_current_task',
          privacyLocked ? 'التطبيق مقفول' : currentTask,
        );
        await HomeWidget.saveWidgetData<String>(
          'saaty_current_subtask',
          privacyLocked ? '' : currentSubtask,
        );
        await HomeWidget.saveWidgetData<int>('saaty_focus_minutes', focusMinutes);
      }

      // The watch face (#168). Painted here rather than in the provider: a
      // RemoteViews layout cannot draw an arc, so the ring, its ticks, the
      // day's progress and the hour dots leave as one PNG. Skipped on the
      // background-isolate path, which has no engine to paint with.
      if (!preserveFocusWidget) {
        final face = watchFaceGeometry(
          loggedHours: todayEntries.map((e) => e.hour),
          now: now,
        );
        final streakLine = streakDays <= 0
            ? '🔥 ابدأ سلسلتك النهارده'
            : '🔥 ${countWithUnit(streakDays, streakDays == 1 ? 'يوم' : 'أيام')} متتالية';
        await HomeWidget.saveWidgetData<int>(
          'saaty_hours_today',
          face.hoursToday,
        );
        await HomeWidget.saveWidgetData<String>('saaty_streak_text', streakLine);
        // Painting is the one step that needs an engine. It is boxed off on
        // purpose: a failure here must not take the rest of the push with it,
        // or a widget whose face cannot be drawn would also stop updating its
        // text - and every card would keep whatever it last showed.
        try {
          final large = await paintWatchFace(face: face, size: 264);
          if (large != null) {
            await HomeWidget.saveWidgetData<String>(
              'saaty_face_png',
              encodeWatchFace(large),
            );
          }
          final small = await paintWatchFace(face: face, size: 176);
          if (small != null) {
            await HomeWidget.saveWidgetData<String>(
              'saaty_face_png_small',
              encodeWatchFace(small),
            );
          }
        } catch (e, st) {
          logError('paintWatchFace', e, st);
        }
      }

      await HomeWidget.updateWidget(androidName: 'SaatyHomeWidgetProvider');
      if (!preserveFocusWidget) {
        await HomeWidget.updateWidget(androidName: 'SaatyStreakWidgetProvider');
        await HomeWidget.updateWidget(androidName: 'SaatyFocusWidgetProvider');
      }
    } catch (e, st) {
      logError('updateHomeWidget', e, st);
    }
  }

  /// Pushes the focus widget face (#168, display half).
  ///
  /// Only the display keys are written here, and only when the caller decided
  /// the face actually changed: a running session pushes once on start and
  /// then leaves the launcher's `Chronometer` to tick on its own.
  static Future<void> syncFocusWidget(FocusWidgetSnapshot snapshot) async {
    if (!AppDependencies.current.capabilities.supportsHomeWidgets) return;
    try {
      for (final entry in focusWidgetPrefs(snapshot).entries) {
        final value = entry.value;
        if (value is String) {
          await HomeWidget.saveWidgetData<String>(entry.key, value);
        } else if (value is int) {
          await HomeWidget.saveWidgetData<int>(entry.key, value);
        } else if (value is bool) {
          await HomeWidget.saveWidgetData<bool>(entry.key, value);
        }
      }
      await HomeWidget.updateWidget(androidName: 'SaatyFocusWidgetProvider');
    } catch (e, st) {
      logError('syncFocusWidget', e, st);
    }
  }
}
