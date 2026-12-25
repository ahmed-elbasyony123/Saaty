import '../models/app_models.dart';
import '../models/signal_coverage.dart';

/// The measured sleep <-> focus comparison.
///
/// Only built when both buckets reach [SignalThresholds.sleepFocusDaysPerBucket]
/// matched days over at least [SignalThresholds.sleepFocusSpanDays]; until then
/// the analysis stays a collecting state and no number is produced.
class SleepImpactReport {
  final double avgFocusGoodSleep; // days with >= 7h sleep
  final double avgFocusLowSleep; // days with < 7h sleep
  final int goodDays;
  final int lowDays;
  final String insight;

  SleepImpactReport({
    required this.avgFocusGoodSleep,
    required this.avgFocusLowSleep,
    required this.goodDays,
    required this.lowDays,
    required this.insight,
  });

  /// Absolute difference on the 1..4 focus scale. The audit is explicit that
  /// a percentage of an ordinal score is not a measurement.
  double get focusDiff => avgFocusGoodSleep - avgFocusLowSleep;
}

/// Either the measured comparison or the collecting state that replaces it.
class SleepFocusAnalysis {
  /// Null while there is not enough data to say anything.
  final SleepImpactReport? report;
  final int goodDays;
  final int lowDays;
  final int spanDays;

  SleepFocusAnalysis({
    required this.report,
    required this.goodDays,
    required this.lowDays,
    required this.spanDays,
  });

  bool get isCollecting => report == null;

  /// Days toward the minimum, so a card can show "2 من 5".
  int get progressDays =>
      goodDays < lowDays ? goodDays : lowDays;

  /// The honest "collecting data" state (audit section 7).
  String get collectingMessage =>
      'لسه بنجمع بياناتك. محتاجين ${SignalThresholds.sleepFocusDaysPerBucket} أيام نوم مسجّل معاها ساعات تركيز عشان نقولك إيه علاقة نومك بتركيزك.\n'
      'عندك: $progressDays من ${SignalThresholds.sleepFocusDaysPerBucket}. سجّل نومك من الكارت اللي فوق.';
}

class HealthCoachService {
  /// Compares focus on well-slept days with focus on short-sleep days.
  ///
  /// Returns a collecting state instead of constants when either bucket is
  /// under the minimum. The old code fell back to 3.4 and 2.2 here, which is
  /// what produced the "+55%" claim with zero data.
  static SleepFocusAnalysis analyzeSleepFocus({
    required List<HealthLog> healthLogs,
    required List<JournalEntry> entries,
    DateTime? now,
  }) {
    final sleepByDate = <String, double>{};
    for (final h in healthLogs) {
      final sleep = h.sleepHours;
      if (sleep != null) sleepByDate[h.date] = sleep;
    }

    final goodScores = <int>[];
    final lowScores = <int>[];
    final goodDates = <String>{};
    final lowDates = <String>{};

    for (final e in entries) {
      if (e.isDeleted) continue;
      final sleep = sleepByDate[e.date];
      if (sleep == null) continue;
      // A day with no mood has no focus value to compare, so it drops out of
      // the buckets rather than counting as an average day.
      final score = e.focusScore;
      if (score == null) continue;
      if (sleep >= 7.0) {
        goodScores.add(score);
        goodDates.add(e.date);
      } else {
        lowScores.add(score);
        lowDates.add(e.date);
      }
    }

    final allDates = [...goodDates, ...lowDates].toList()..sort();
    var spanDays = 0;
    if (allDates.isNotEmpty) {
      final first = DateTime.tryParse(allDates.first);
      final last = DateTime.tryParse(allDates.last);
      if (first != null && last != null) {
        spanDays = last.difference(first).inDays;
      }
    }

    final enough = goodDates.length >= SignalThresholds.sleepFocusDaysPerBucket &&
        lowDates.length >= SignalThresholds.sleepFocusDaysPerBucket &&
        spanDays >= SignalThresholds.sleepFocusSpanDays;

    if (!enough) {
      return SleepFocusAnalysis(
        report: null,
        goodDays: goodDates.length,
        lowDays: lowDates.length,
        spanDays: spanDays,
      );
    }

    final goodAvg = goodScores.reduce((a, b) => a + b) / goodScores.length;
    final lowAvg = lowScores.reduce((a, b) => a + b) / lowScores.length;
    final diff = goodAvg - lowAvg;

    final insight = diff > 0
        ? 'في الأيام التي نمت فيها 7 ساعات أو أكثر، متوسط تركيزك ${goodAvg.toStringAsFixed(1)} مقابل ${lowAvg.toStringAsFixed(1)} في أيام النوم الأقل '
            '(فرق ${diff.toStringAsFixed(1)} نقطة على مقياس 4) — على أساس ${goodDates.length} يوم و${lowDates.length} يوم.'
        : 'متوسط تركيزك في أيام النوم 7 ساعات أو أكثر ${goodAvg.toStringAsFixed(1)} مقابل ${lowAvg.toStringAsFixed(1)} في أيام النوم الأقل '
            '(فرق ${diff.toStringAsFixed(1)} نقطة على مقياس 4) — على أساس ${goodDates.length} يوم و${lowDates.length} يوم. مفيش فرق واضح لحد الآن.';

    return SleepFocusAnalysis(
      report: SleepImpactReport(
        avgFocusGoodSleep: goodAvg,
        avgFocusLowSleep: lowAvg,
        goodDays: goodDates.length,
        lowDays: lowDates.length,
        insight: insight,
      ),
      goodDays: goodDates.length,
      lowDays: lowDates.length,
      spanDays: spanDays,
    );
  }

  /// The peak-hour sentence, or the collecting state that replaces it.
  ///
  /// Single samples no longer count: the hour needs
  /// [SignalThresholds.peakHourEntries] work/study entries across
  /// [SignalThresholds.peakHourDistinctDays] distinct days, and rest or
  /// distraction hours never become a "peak".
  static String peakHourInsight({
    required List<JournalEntry> entries,
    required SignalCoverage coverage,
  }) {
    if (!coverage.peakHourReady) {
      final hourPart = coverage.busiestHour == null
          ? 'عندك: 0 من ${SignalThresholds.peakHourEntries}.'
          : 'عندك: ${coverage.busiestHourEntries} من ${SignalThresholds.peakHourEntries} في الساعة ${formatHourArabic(coverage.busiestHour!)}.';
      return 'مش عارفين وقت ذروتك لسه. محتاجين ${SignalThresholds.peakHourEntries} ساعات مذاكرة/شغل على الأقل في نفس الساعة، في يومين مختلفين.\n$hourPart';
    }

    final hour = coverage.busiestHour!;
    final scores = entries
        .where((e) =>
            !e.isDeleted &&
            e.hour == hour &&
            kFocusCategories.contains(e.category))
        .map((e) => e.focusScore)
        .whereType<int>()
        .toList();
    if (scores.isEmpty) {
      return 'أعلى ذروة لتركيزك هي حول الساعة ${formatHourArabic(hour)} — '
          'على أساس ${coverage.busiestHourEntries} ساعة في ${coverage.busiestHourDays} أيام. احجز هذه الساعة لأصعب مهمة يومياً!';
    }
    final avg = scores.reduce((a, b) => a + b) / scores.length;
    return 'أعلى ذروة لتركيزك هي حول الساعة ${formatHourArabic(hour)} (متوسط تركيز ${avg.toStringAsFixed(1)}/4) — '
        'على أساس ${coverage.busiestHourEntries} ساعة في ${coverage.busiestHourDays} أيام. احجز هذه الساعة لأصعب مهمة يومياً!';
  }

  /// 100% On-Device Offline Arabic Productivity Coach (zero internet, instant SQLite reasoning)
  static String answerLocally({
    required String question,
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required List<HealthLog> healthLogs,
    DateTime? now,
  }) {
    final q = question.toLowerCase();
    final live = entries.where((e) => !e.isDeleted).toList();
    final coverage = SignalCoverage.from(
      entries: live,
      healthLogs: healthLogs,
      now: now,
    );

    // 1. Best focus time
    if (q.contains('وقت') ||
        q.contains('ذروة') ||
        q.contains('أذاكر') ||
        q.contains('متى')) {
      return peakHourInsight(entries: live, coverage: coverage);
    }

    // 2. Sleep / health impact
    if (q.contains('نوم') || q.contains('تعب') || q.contains('صحة') || q.contains('طاقة')) {
      final analysis = analyzeSleepFocus(
        healthLogs: healthLogs,
        entries: live,
        now: now,
      );
      if (healthLogs.isEmpty) {
        return 'لسه مسجّلتش ساعات نوم. سجّل نومك من كارت الصحة فوق وأنا أحسبلك علاقته بتركيزك.\n'
            '${analysis.collectingMessage}';
      }
      final sleepValues =
          healthLogs.map((h) => h.sleepHours).whereType<double>().toList();
      if (sleepValues.isEmpty) {
        return 'لسه مسجّلتش ساعات نوم. سجّل نومك من كارت الصحة فوق وأنا أحسبلك علاقته بتركيزك.\n'
            '${analysis.collectingMessage}';
      }
      final loggedDays = sleepValues.length;
      final avgSleep =
          sleepValues.fold<double>(0, (s, v) => s + v) / loggedDays;
      final prefix =
          'متوسط نومك المسجّل هو ${avgSleep.toStringAsFixed(1)} ساعة يومياً على أساس $loggedDays يوم مسجّل.';
      return analysis.isCollecting
          ? '$prefix\n${analysis.collectingMessage}'
          : '$prefix ${analysis.report!.insight}';
    }

    // 3. Delayed goals
    if (q.contains('هدف') || q.contains('أهداف') || q.contains('متأخر')) {
      if (goals.isEmpty) {
        return 'لا توجد أهداف مضافة حالياً. أضف هدفاً من تبويب الأهداف لأتابعه معك.';
      }
      final stale = goals.where((g) => g.isStale).toList();
      if (stale.isNotEmpty) {
        final days = stale.first.staleDays;
        final since = days == null ? '' : ' ولم تعمل عليه منذ $days يوم';
        return 'أكثر هدف يحتاج انتباهك الآن هو "${stale.first.title}" (تقدمه ${stale.first.progressPercent}%$since). ابدأ به جلسة 25 دقيقة اليوم!';
      }
      final lowest = goals.reduce((a, b) => a.progressPercent <= b.progressPercent ? a : b);
      return 'كل أهدافك نشطة! أقلها تقدماً حالياً هو "${lowest.title}" بنسبة ${lowest.progressPercent}% (${lowest.loggedHours}/${lowest.targetHours} ساعة).';
    }

    // 4. Tomorrow plan / general summary
    if (live.isEmpty) {
      return 'لسه مفيش ساعات مسجّلة. سجّل أول ساعة من شاشة اليوم وأنا أقولك أكتر تصنيف بياخد وقتك.\n'
          'نصيحة عامة مش من بياناتك: 7-8 ساعات نوم و30 دقيقة مشي يومياً.';
    }
    final topCats = <String, int>{};
    final slots = <String>{};
    for (final e in live) {
      topCats[e.category] = (topCats[e.category] ?? 0) + 1;
      slots.add('${e.date}#${e.hour}');
    }
    final topCat = topCats.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    return 'لديك ${slots.length} ساعة موثّقة محلياً وأكثرها في "$topCat". اقتراحي لغدٍ: ابدأ بأهم هدف في أول ساعتين من يومك.\n'
        'نصيحة عامة مش من بياناتك: 7-8 ساعات نوم و30 دقيقة مشي لتثبيت طاقتك.';
  }
}
