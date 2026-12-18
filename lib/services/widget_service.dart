import 'package:home_widget/home_widget.dart';
import '../models/app_models.dart';
import 'app_log.dart';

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
    bool preserveFocusWidget = false,
  }) async {
    try {
      final today = formatDateKey(DateTime.now());
      final todayEntries = entries.where((e) => e.date == today).toList()
        ..sort((a, b) => b.hour.compareTo(a.hour));

      final lastSummary = todayEntries.isNotEmpty
          ? '${formatHourArabic(todayEntries.first.hour)}: ${todayEntries.first.text}'
          : 'لم تسجّل أي ساعة اليوم بعد — اضغط للتسجيل';
      final interval = normalizeCheckinInterval(checkinIntervalHours);
      final currentSlot =
          slotStartForHour(DateTime.now().hour, startHour, interval);
      var nextHour = currentSlot + interval;
      if (nextHour > 23) nextHour = startHour;

      // Saaty mood for the Duolingo-style widgets.
      final String mood;
      final String moodText;
      final String daysWord = streakDays == 1 ? 'يوم' : 'أيام';
      if (todayEntries.isNotEmpty) {
        mood = 'happy';
        moodText = streakDays > 0
            ? 'عاش! سلسلتك $streakDays $daysWord مستمرة 🔥'
            : 'عاش! سجّلت أول فترة اليوم 🔥';
      } else if (streakDays > 0) {
        mood = 'worried';
        moodText = 'سلسلتك $streakDays $daysWord في خطر! سجّل دلوقتي ⏳';
      } else if (entries.isNotEmpty) {
        mood = 'sad';
        moodText = 'وحشتني.. ارجع ابدأ سلسلة جديدة اليوم';
      } else {
        mood = 'happy';
        moodText = 'أهلاً بيك! ابدأ سلسلتك الأولى اليوم 🔥';
      }

      await HomeWidget.saveWidgetData<String>('saaty_mood', mood);
      await HomeWidget.saveWidgetData<String>('saaty_mood_text', moodText);
      await HomeWidget.saveWidgetData<String>('saaty_streak', '🔥 $streakDays يوم');
      await HomeWidget.saveWidgetData<String>('saaty_streak_short', '🔥 $streakDays');
      await HomeWidget.saveWidgetData<String>('saaty_hours_short', '${todayEntries.length} ساعات اليوم');
      await HomeWidget.saveWidgetData<String>(
        'saaty_count',
        '${todayEntries.length} ساعات مسجّلة • $focusMinutesToday د تركيز',
      );
      await HomeWidget.saveWidgetData<String>('saaty_last_log', lastSummary);
      await HomeWidget.saveWidgetData<String>(
        'saaty_next_checkin',
        'التنبيه القادم: ${formatHourArabic(nextHour)}',
      );
      if (!preserveFocusWidget) {
        await HomeWidget.saveWidgetData<String>('saaty_current_task', currentTask);
        await HomeWidget.saveWidgetData<String>('saaty_current_subtask', currentSubtask);
        await HomeWidget.saveWidgetData<int>('saaty_focus_minutes', focusMinutes);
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
}
