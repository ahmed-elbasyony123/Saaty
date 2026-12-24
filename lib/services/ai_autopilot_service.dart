import '../models/app_models.dart';
import '../models/signal_coverage.dart';
import 'taxonomy_service.dart';

class AutoClassification {
  final String category;

  /// Null when the text said nothing about how the user felt. Guessing 😊 made
  /// every unclassified entry look like a solid 3/4 focus day.
  final String? mood;
  final String? matchedGoalId;

  AutoClassification({
    required this.category,
    this.mood,
    this.matchedGoalId,
  });
}

/// The computed burnout index. Every field that can be missing is nullable:
/// a component with no data is absent, not a constant.
class BurnoutReport {
  final String level; // 'منخفض' | 'متوسط' | 'مرتفع'
  final int riskScore; // 0..100 weighted index, not a probability
  final String explanation;
  final int recommendedFocusMin;
  final int recommendedBreakMin;

  /// Null when there is no consecutive-hour data to compare.
  final double? avgFirstHourFocus;
  final double? avgLaterHoursFocus;

  /// Null when no day has two consecutive work/study hours.
  final int? fatigueDropPercent;

  /// Null when there is no sleep log inside the window.
  final double? avgSleepHours;

  final int lateNightHours;
  final int restHours;
  final int sampleSize;
  final List<String> mathBreakdown;

  BurnoutReport({
    required this.level,
    required this.riskScore,
    required this.explanation,
    required this.recommendedFocusMin,
    required this.recommendedBreakMin,
    this.avgFirstHourFocus,
    this.avgLaterHoursFocus,
    this.fatigueDropPercent,
    this.avgSleepHours,
    this.lateNightHours = 0,
    this.restHours = 0,
    this.sampleSize = 0,
    this.mathBreakdown = const [],
  });
}

/// Either the index or the collecting state that replaces it, plus the
/// coverage counts the card needs to show its progress.
class BurnoutAnalysis {
  final BurnoutReport? report;
  final SignalCoverage coverage;

  BurnoutAnalysis({required this.report, required this.coverage});

  bool get isCollecting => report == null;

  /// The honest "collecting data" state (audit section 7).
  String get collectingMessage =>
      'كاشف الإرهاق بيجمع بيانات. محتاج ${SignalThresholds.burnoutWorkDays} أيام فيها ساعات عمل أو مذاكرة، '
      'و${SignalThresholds.burnoutConsecutiveDays} أيام فيهم ساعتين متتاليتين، '
      'و${SignalThresholds.burnoutSleepDays} أيام نوم مسجّل.\n'
      'أيام العمل: ${coverage.workStudyDays}/${SignalThresholds.burnoutWorkDays} • '
      'ساعات متتالية: ${coverage.consecutiveRunDays}/${SignalThresholds.burnoutConsecutiveDays} • '
      'نوم: ${coverage.sleepDays}/${SignalThresholds.burnoutSleepDays}';
}

class AiAutoPilotService {
  static const _categoryKeywords = <String, List<String>>{
    'عمل': [
      'مشروع', 'كود', 'برمجة', 'اجتماع', 'عميل', 'تقرير', 'شغل', 'تطوير',
      'تصميم', 'بريد', 'إيميل', 'تطبيق', 'مهمة', 'فريق', 'مراجعة', 'عمل',
    ],
    'دراسة': [
      'مذاكرة', 'ذاكرت', 'كورس', 'محاضرة', 'كتاب', 'قراءة', 'قرأت', 'امتحان',
      'بحث', 'تلخيص', 'درس', 'تعلم', 'فصل', 'جامعة', 'دراسة',
    ],
    'صحة': [
      'جيم', 'رياضة', 'تمرين', 'مشي', 'جري', 'نوم', 'دكتور', 'أكل صحي',
      'سباحة', 'تأمل', 'صحة',
    ],
    'راحة': [
      'راحة', 'استراحة', 'فيلم', 'مسلسل', 'قهوة', 'غداء', 'عشاء', 'فطار',
      'ألعاب', 'خروج', 'نزهة', 'أصدقاء',
    ],
    'تشتت': ['تشتت', 'سوشيال', 'تيك توك', 'يوتيوب', 'تسويف', 'تصفح'],
    'شخصي': ['عائلة', 'بيت', 'تسوق', 'مشوار', 'أهلي', 'مكالمة', 'تنظيم', 'شخصي'],
  };

  static AutoClassification classifyText(String text, List<Goal> goals) {
    final lower = text.toLowerCase();
    // Nothing matched means the app does not know, and says so.
    var bestCat = TaxonomyService.uncategorized;
    int bestHits = 0;
    _categoryKeywords.forEach((cat, words) {
      int hits = 0;
      for (final w in words) {
        if (lower.contains(w)) hits++;
      }
      if (hits > bestHits) {
        bestHits = hits;
        bestCat = cat;
      }
    });

    // Only a word the user actually wrote sets a mood. No default: an entry
    // with nothing said about it carries no mood.
    String? mood;
    if (lower.contains('تعب') || lower.contains('مرهق') || lower.contains('نعسان') || lower.contains('صداع')) {
      mood = '😴';
    } else if (lower.contains('تركيز') || lower.contains('أنجزت') || lower.contains('خلصت') || lower.contains('عميق')) {
      mood = '🔥';
    } else if (lower.contains('عادي') || lower.contains('مشتت')) {
      mood = '😐';
    }

    String? matchedGoalId;
    int bestGoalScore = 0;
    for (final g in goals) {
      final tokens = g.title.split(RegExp(r'\s+')).where((t) => t.length >= 3).toList();
      int score = 0;
      for (final tok in tokens) {
        if (lower.contains(tok.toLowerCase())) score += 2;
      }
      if (g.category == bestCat && bestHits > 0) score += 1;
      if (score >= 2 && score > bestGoalScore) {
        bestGoalScore = score;
        matchedGoalId = g.id;
      }
    }

    return AutoClassification(category: bestCat, mood: mood, matchedGoalId: matchedGoalId);
  }

  /// Weighted fatigue index over the last [SignalThresholds.windowDays] days.
  ///
  /// Every component needs its own minimum; until all three are met the
  /// analysis is a collecting state and no score is produced. The old code
  /// returned a hardcoded 10 for an empty account, invented a 3.0/4 fatigue
  /// baseline and a 7.0 h sleep average, subtracted 8 points for the absence
  /// of rest data, and clamped the result into 8..96 so it always looked
  /// computed.
  static BurnoutAnalysis analyzeBurnout(
    List<JournalEntry> entries, {
    List<HealthLog> healthLogs = const [],
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final cutoff = today.subtract(const Duration(days: SignalThresholds.windowDays));
    final live = entries.where((e) => !e.isDeleted).toList();
    final coverage = SignalCoverage.from(
      entries: live,
      healthLogs: healthLogs,
      now: today,
    );

    final recent = live.where((e) {
      final dt = DateTime.tryParse(e.date);
      return dt != null && !dt.isBefore(cutoff);
    }).toList();

    if (!coverage.burnoutReady || recent.isEmpty) {
      return BurnoutAnalysis(report: null, coverage: coverage);
    }

    // 1. Consecutive-hour focus decay curve, work/study hours only.
    final byDate = <String, List<JournalEntry>>{};
    for (final e in recent) {
      if (kFocusCategories.contains(e.category)) {
        byDate.putIfAbsent(e.date, () => []).add(e);
      }
    }

    final firstHourScores = <int>[];
    final laterHourScores = <int>[];
    var maxConsecutiveBlock = 1;

    for (final dayList in byDate.values) {
      dayList.sort((a, b) => a.hour.compareTo(b.hour));
      var runLen = 0;
      int? prevH;
      for (final e in dayList) {
        if (prevH != null && e.hour == prevH + 1) {
          runLen++;
        } else {
          runLen = 1;
        }
        prevH = e.hour;
        if (runLen > maxConsecutiveBlock) maxConsecutiveBlock = runLen;
        final score = e.focusScore;
        if (score == null) continue;
        if (runLen == 1) {
          firstHourScores.add(score);
        } else {
          laterHourScores.add(score);
        }
      }
    }

    // No invented baseline: with no within-day run there is no decay figure.
    double? avgFirst;
    double? avgLater;
    int? decayPct;
    if (firstHourScores.isNotEmpty && laterHourScores.isNotEmpty) {
      avgFirst = firstHourScores.reduce((a, b) => a + b) / firstHourScores.length;
      avgLater = laterHourScores.reduce((a, b) => a + b) / laterHourScores.length;
      if (avgFirst > 0) {
        decayPct = (((avgFirst - avgLater) / avgFirst) * 100).round().clamp(0, 100);
      }
    }

    // 2. Sleep deficit, inside the same window, with no default when missing.
    final windowHealth = healthLogs.where((h) {
      final dt = DateTime.tryParse(h.date);
      return dt != null && !dt.isBefore(cutoff);
    }).toList();
    double? avgSleep;
    var sleepPenalty = 0;
    final sleepValues =
        windowHealth.map((h) => h.sleepHours).whereType<double>().toList();
    if (sleepValues.length >= SignalThresholds.burnoutSleepDays) {
      avgSleep = sleepValues.fold<double>(0, (s, v) => s + v) / sleepValues.length;
      sleepPenalty =
          avgSleep < 7.0 ? ((7.0 - avgSleep) * 16).round().clamp(0, 32) : 0;
    }

    // 3. Workload, late-night and recovery ratios.
    // A day with no mood logged is not evidence of low focus.
    final lowFocusCount =
        recent.where((e) => (e.focusScore ?? 99) <= 2).length;
    final lowFocusRatio = lowFocusCount / recent.length;
    final lateNightCount = recent
        .where((e) => e.hour >= 22 && kFocusCategories.contains(e.category))
        .length;
    final restCount = recent
        .where((e) => e.category == kRestCategory || e.category == kHealthCategory)
        .length;
    final distractionCount =
        recent.where((e) => e.category == kDistractionCategory).length;
    final distractionRatio = distractionCount / recent.length;

    // Weighted composite index (0..100). Weights are hand-tuned and published
    // as such; this is an index, not a statistic.
    final decayWeight = ((decayPct ?? 0) * 0.45).round();
    final lowFocusWeight = (lowFocusRatio * 35).round();
    final lateWeight = (lateNightCount * 8).clamp(0, 24);
    final distractionWeight = (distractionRatio * 20).round();
    // Rest only ever reduces the index when rest was actually logged; absence
    // of rest data is not evidence of burnout.
    final recoveryBonus = restCount > 0 ? (restCount * 4).clamp(0, 14) : 0;

    final risk = (decayWeight +
            lowFocusWeight +
            sleepPenalty +
            lateWeight +
            distractionWeight -
            recoveryBonus)
        .clamp(0, 100);

    // Rule-of-thumb focus/break split, not derived from the data.
    final int recFocus;
    final int recBreak;
    final String level;
    final String explanation;

    if (risk >= 65 || (decayPct ?? 0) >= 30) {
      level = 'مرتفع';
      recFocus = 20;
      recBreak = 8;
      final sleepPart = avgSleep == null
          ? ''
          : ' مع متوسط نوم ${avgSleep.toStringAsFixed(1)} س';
      final decayPart = decayPct == null
          ? 'من غير بيانات ساعات متتالية كفاية'
          : 'تركيزك يهبط بنسبة $decayPct% بعد الساعة الأولى المتواصلة';
      explanation =
          '$decayPart$sleepPart. جلسات 20 د تركيز / 8 د راحة تقليل الإجهاد — قاعدة تقريبية مش مشتقة من بياناتك.';
    } else if (risk >= 38 || (decayPct ?? 0) >= 15) {
      level = 'متوسط';
      recFocus = 25;
      recBreak = 6;
      final decayPart = decayPct == null
          ? 'مفيش ساعات متتالية كفاية لقياس الهبوط'
          : 'هبوط تركيزك التدريجي ($decayPct%) متوازن';
      explanation =
          '$decayPart؛ جلسات 25 د مع راحة 6 د — قاعدة تقريبية مش مشتقة من بياناتك.';
    } else {
      level = 'منخفض';
      recFocus = (avgFirst ?? 0) >= 3.4 ? 40 : 35;
      recBreak = 5;
      final focusPart = avgFirst == null
          ? 'مفيش بيانات كفاية لمنحنى التعب'
          : 'متوسط تركيزك ${avgFirst.toStringAsFixed(1)}/4';
      explanation =
          '$focusPart وهبوط التعب ${decayPct == null ? 'غير متاح' : '$decayPct%'}. كتل 40 د شغل آمنة نسبياً — قاعدة تقريبية مش مشتقة من بياناتك.';
    }

    final breakdown = <String>[
      if (avgFirst != null && avgLater != null && decayPct != null)
        'منحنى التعب: الساعة 1 (${avgFirst.toStringAsFixed(1)}/4) ← الساعات التالية (${avgLater.toStringAsFixed(1)}/4) = هبوط $decayPct%'
      else
        'منحنى التعب: محتاج ${SignalThresholds.burnoutConsecutiveDays} أيام فيها ساعتين متتاليتين (عندك ${coverage.consecutiveRunDays}).',
      if (avgSleep != null)
        'متوسط النوم (${windowHealth.length} يوم داخل ${SignalThresholds.windowDays} يوم): ${avgSleep.toStringAsFixed(1)} ساعة (تأثير: +$sleepPenalty)'
      else
        'متوسط النوم: محتاج ${SignalThresholds.burnoutSleepDays} أيام نوم مسجّل (عندك ${coverage.sleepDays}).',
      'العمل المتأخر (بعد 10 م): $lateNightCount ساعة • ساعات الراحة/الصحة: $restCount',
      'نسبة التشتت: ${(distractionRatio * 100).round()}% • أطول سلسلة عمل متواصل: $maxConsecutiveBlock س',
      'الأوزان (0.45 للهبوط، 35 لنسبة التركيز المنخفض، 8 لكل ساعة متأخرة، 20 لنسبة التشتت) أوزان ثابتة، والنتيجة مؤشر مش احتمال.',
    ];

    return BurnoutAnalysis(
      report: BurnoutReport(
        level: level,
        riskScore: risk,
        explanation: explanation,
        recommendedFocusMin: recFocus,
        recommendedBreakMin: recBreak,
        avgFirstHourFocus: avgFirst,
        avgLaterHoursFocus: avgLater,
        fatigueDropPercent: decayPct,
        avgSleepHours: avgSleep,
        lateNightHours: lateNightCount,
        restHours: restCount,
        sampleSize: recent.length,
        mathBreakdown: breakdown,
      ),
      coverage: coverage,
    );
  }
}
