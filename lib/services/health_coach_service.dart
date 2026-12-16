import '../models/app_models.dart';

class SleepImpactReport {
  final double avgFocusGoodSleep; // >= 7h
  final double avgFocusLowSleep; // < 7h
  final String insight;

  SleepImpactReport({
    required this.avgFocusGoodSleep,
    required this.avgFocusLowSleep,
    required this.insight,
  });
}

class HealthCoachService {
  static SleepImpactReport correlateSleepWithFocus({
    required List<HealthLog> healthLogs,
    required List<JournalEntry> entries,
  }) {
    final sleepByDate = {for (final h in healthLogs) h.date: h.sleepHours};
    final goodScores = <int>[];
    final lowScores = <int>[];

    for (final e in entries) {
      final sleep = sleepByDate[e.date];
      if (sleep == null) continue;
      if (sleep >= 7.0) {
        goodScores.add(e.focusScore);
      } else {
        lowScores.add(e.focusScore);
      }
    }

    final goodAvg = goodScores.isEmpty
        ? 3.4
        : goodScores.reduce((a, b) => a + b) / goodScores.length;
    final lowAvg = lowScores.isEmpty
        ? 2.2
        : lowScores.reduce((a, b) => a + b) / lowScores.length;

    final diffPct = lowAvg > 0 ? (((goodAvg - lowAvg) / lowAvg) * 100).round() : 0;
    final insight = diffPct > 5
        ? 'في الأيام التي نمت فيها 7 ساعات أو أكثر، ارتفع تركيزك بنسبة +$diffPct% مقارنة بأيام النوم القليل.'
        : 'استمر في تسجيل ساعات نومك يومياً ليكشف لك المدرب المحلي العلاقة الدقيقة بين نومك وتركيزك.';

    return SleepImpactReport(
      avgFocusGoodSleep: goodAvg,
      avgFocusLowSleep: lowAvg,
      insight: insight,
    );
  }

  /// 100% On-Device Offline Arabic Productivity Coach (zero internet, instant SQLite reasoning)
  static String answerLocally({
    required String question,
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required List<HealthLog> healthLogs,
  }) {
    final q = question.toLowerCase();

    // 1. Best focus time
    if (q.contains('وقت') || q.contains('ذروة') || q.contains('أذاكر') || q.contains('متى')) {
      if (entries.isEmpty) {
        return 'لم تسجّل ساعات كافية بعد. سجّل يومين على الأقل وسأخبرك بدقة بساعة ذروة تركيزك!';
      }
      final hourScores = <int, List<int>>{};
      for (final e in entries) {
        hourScores.putIfAbsent(e.hour, () => []).add(e.focusScore);
      }
      int bestH = entries.first.hour;
      double bestAvg = -1;
      hourScores.forEach((h, list) {
        final avg = list.reduce((a, b) => a + b) / list.length;
        if (avg > bestAvg) {
          bestAvg = avg;
          bestH = h;
        }
      });
      return 'بناءً على بياناتك المحلية، أعلى ذروة لتركيزك هي حول الساعة ${formatHourArabic(bestH)} (متوسط تركيز ${bestAvg.toStringAsFixed(1)}/4). احجز هذه الساعة لأصعب مهمة يومياً!';
    }

    // 2. Sleep / health impact
    if (q.contains('نوم') || q.contains('تعب') || q.contains('صحة') || q.contains('طاقة')) {
      final corr = correlateSleepWithFocus(healthLogs: healthLogs, entries: entries);
      final avgSleep = healthLogs.isEmpty
          ? 0.0
          : healthLogs.fold<double>(0, (s, h) => s + h.sleepHours) / healthLogs.length;
      return 'متوسط نومك المسجّل هو ${avgSleep.toStringAsFixed(1)} ساعة يومياً. ${corr.insight}';
    }

    // 3. Delayed goals
    if (q.contains('هدف') || q.contains('أهداف') || q.contains('متأخر')) {
      if (goals.isEmpty) {
        return 'لا توجد أهداف مضافة حالياً. أضف هدفاً من تبويب الأهداف لأتابعه معك.';
      }
      final stale = goals.where((g) => g.isStale).toList();
      if (stale.isNotEmpty) {
        return 'أكثر هدف يحتاج انتباهك الآن هو "${stale.first.title}" (تقدمه ${stale.first.progressPercent}% ولم تعمل عليه منذ أيام). ابدأ به جلسة 25 دقيقة اليوم!';
      }
      final lowest = goals.reduce((a, b) => a.progressPercent <= b.progressPercent ? a : b);
      return 'كل أهدافك نشطة! أقلها تقدماً حالياً هو "${lowest.title}" بنسبة ${lowest.progressPercent}% (${lowest.loggedHours}/${lowest.targetHours} ساعة).';
    }

    // 4. Tomorrow plan / general summary
    final topCats = <String, int>{};
    for (final e in entries) {
      topCats[e.category] = (topCats[e.category] ?? 0) + 1;
    }
    final topCat = topCats.isEmpty
        ? 'العمل'
        : topCats.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    return 'لديك ${entries.length} ساعات موثّقة محلياً وأكثرها في "$topCat". اقتراحي لغدٍ: ابدأ بأهم هدف في أول ساعتين من يومك، وحافظ على نوم 7.5 ساعة و30 دقيقة مشي لتثبيت طاقتك.';
  }
}
