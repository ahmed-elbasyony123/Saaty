import '../models/app_models.dart';

/// Builds the evening recap text. Pure: used by notifications and tests.
class RecapService {
  static const String title = '🌙 ملخص يومك في ساعتي';
  static const String genericBody =
      'افتح ساعتي لترى ساعاتك اليوم وسلسلتك ونصيحة صغيرة للغد.';

  static int hoursToday(List<JournalEntry> entries, {DateTime? now}) {
    final key = formatDateKey(now ?? DateTime.now());
    return entries.where((e) => e.date == key).length;
  }

  static String buildBody({
    required int hoursToday,
    required int streakDays,
  }) {
    final parts = <String>[];
    if (hoursToday <= 0) {
      parts.add('لم تسجّل ساعات اليوم بعد.');
    } else if (hoursToday == 1) {
      parts.add('سجّلت ساعة واحدة اليوم.');
    } else {
      parts.add('سجّلت $hoursToday ساعات اليوم.');
    }
    if (streakDays > 0) {
      parts.add('سلسلتك $streakDays يوم — حافظ عليها.');
    }
    if (hoursToday < 3) {
      parts.add('لو قدرت، سجّل ساعة إضافية قبل النوم.');
    } else {
      parts.add('أحسنت! راجع يومك وخد قسط راحة.');
    }
    return parts.join(' ');
  }
}
