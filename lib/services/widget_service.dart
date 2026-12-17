import 'package:home_widget/home_widget.dart';
import '../models/app_models.dart';
import 'app_log.dart';

class WidgetService {
  static Future<void> updateHomeWidget({
    required List<JournalEntry> entries,
    required int focusMinutesToday,
    int streakDays = 0,
    String currentTask = 'العمل على أهم مهمة اليوم',
    int startHour = 8,
    int checkinIntervalHours = 1,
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
      await HomeWidget.saveWidgetData<String>('saaty_current_task', currentTask);

      await HomeWidget.updateWidget(androidName: 'SaatyHomeWidgetProvider');
      await HomeWidget.updateWidget(androidName: 'SaatyStreakWidgetProvider');
      await HomeWidget.updateWidget(androidName: 'SaatyFocusWidgetProvider');
    } catch (e, st) {
      logError('updateHomeWidget', e, st);
    }
  }
}
