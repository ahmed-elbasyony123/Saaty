import '../models/app_models.dart';

class AutoClassification {
  final String category;
  final String mood;
  final String? matchedGoalId;

  AutoClassification({
    required this.category,
    required this.mood,
    this.matchedGoalId,
  });
}

class BurnoutReport {
  final String level; // 'منخفض' | 'متوسط' | 'مرتفع'
  final int riskScore; // 0..100
  final String explanation;
  final int recommendedFocusMin;
  final int recommendedBreakMin;
  final double avgFirstHourFocus;
  final double avgLaterHoursFocus;
  final int fatigueDropPercent;
  final double avgSleepHours;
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
    this.avgFirstHourFocus = 0,
    this.avgLaterHoursFocus = 0,
    this.fatigueDropPercent = 0,
    this.avgSleepHours = 0,
    this.lateNightHours = 0,
    this.restHours = 0,
    this.sampleSize = 0,
    this.mathBreakdown = const [],
  });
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
    String bestCat = 'عمل';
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

    String mood = '😊';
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

  /// Real quantitative fatigue & burnout model based on:
  /// 1) Consecutive-hour focus decay curve (Hour 1 vs Hour 2+ in same-day streaks)
  /// 2) Sleep deficit weight (from HealthLog if available)
  /// 3) Late-night cognitive load (>= 22:00)
  /// 4) Recovery/Rest ratio & Distraction ratio
  static BurnoutReport analyzeBurnout(
    List<JournalEntry> entries, {
    List<HealthLog> healthLogs = const [],
  }) {
    final cutoff = DateTime.now().subtract(const Duration(days: 14));
    final recent = entries.where((e) {
      final dt = DateTime.tryParse(e.date);
      return dt != null && !dt.isBefore(cutoff);
    }).toList();

    if (recent.isEmpty) {
      return BurnoutReport(
        level: 'منخفض',
        riskScore: 10,
        explanation: 'سجّل 3 ساعات على الأقل ليبدأ المحرك الرياضي بحساب منحنى هبوط التركيز الخاص بك.',
        recommendedFocusMin: 25,
        recommendedBreakMin: 5,
        mathBreakdown: ['بانتظار بيانات كافية لحساب منحنى التعب الفعلي.'],
      );
    }

    // 1. Group work/study entries by day to compute Consecutive-Hour Focus Decay Curve
    final byDate = <String, List<JournalEntry>>{};
    for (final e in recent) {
      if (e.category == 'عمل' || e.category == 'دراسة') {
        byDate.putIfAbsent(e.date, () => []).add(e);
      }
    }

    final firstHourScores = <int>[];
    final laterHourScores = <int>[];
    int maxConsecutiveBlock = 1;

    for (final dayList in byDate.values) {
      dayList.sort((a, b) => a.hour.compareTo(b.hour));
      int runLen = 0;
      int? prevH;
      for (final e in dayList) {
        if (prevH != null && e.hour == prevH + 1) {
          runLen++;
        } else {
          runLen = 1;
        }
        prevH = e.hour;
        if (runLen > maxConsecutiveBlock) maxConsecutiveBlock = runLen;
        if (runLen == 1) {
          firstHourScores.add(e.focusScore);
        } else {
          laterHourScores.add(e.focusScore);
        }
      }
    }

    final avgFirst = firstHourScores.isEmpty
        ? 3.0
        : firstHourScores.reduce((a, b) => a + b) / firstHourScores.length;
    final avgLater = laterHourScores.isEmpty
        ? avgFirst
        : laterHourScores.reduce((a, b) => a + b) / laterHourScores.length;
    final decayPct = avgFirst > 0
        ? (((avgFirst - avgLater) / avgFirst) * 100).round().clamp(0, 100)
        : 0;

    // 2. Sleep Deficit Factor
    final recentHealth = healthLogs.take(7).toList();
    final avgSleep = recentHealth.isEmpty
        ? 7.0
        : recentHealth.fold<double>(0, (s, h) => s + h.sleepHours) / recentHealth.length;
    final sleepPenalty = avgSleep < 7.0 ? ((7.0 - avgSleep) * 16).round().clamp(0, 32) : 0;

    // 3. Workload, Late-Night & Recovery Ratios
    final lowFocusCount = recent.where((e) => e.focusScore <= 2).length;
    final lowFocusRatio = lowFocusCount / recent.length;
    final lateNightCount = recent.where((e) => e.hour >= 22 && (e.category == 'عمل' || e.category == 'دراسة')).length;
    final restCount = recent.where((e) => e.category == 'راحة' || e.category == 'صحة').length;
    final distractionCount = recent.where((e) => e.category == 'تشتت').length;
    final distractionRatio = distractionCount / recent.length;

    // Weighted Composite Risk Score (0..100)
    final decayWeight = (decayPct * 0.45).round();
    final lowFocusWeight = (lowFocusRatio * 35).round();
    final lateWeight = (lateNightCount * 8).clamp(0, 24);
    final distractionWeight = (distractionRatio * 20).round();
    final recoveryBonus = restCount > 0 ? (restCount * 4).clamp(0, 14) : -8;

    final risk = (decayWeight + lowFocusWeight + sleepPenalty + lateWeight + distractionWeight - recoveryBonus)
        .clamp(8, 96);

    // Mathematically derived Optimal Pomodoro Focus/Break Duration
    int recFocus;
    int recBreak;
    String level;
    String explanation;

    if (risk >= 65 || decayPct >= 30) {
      level = 'مرتفع';
      recFocus = 20;
      recBreak = 8;
      explanation =
          'تركيزك يهبط بنسبة $decayPct% بعد الساعة الأولى المتواصلة (مع متوسط نوم ${avgSleep.toStringAsFixed(1)} س). الجلسات القصيرة (20/8) تمنع الإجهاد وتحافظ على جودة أدائك.';
    } else if (risk >= 38 || decayPct >= 15) {
      level = 'متوسط';
      recFocus = 25;
      recBreak = 6;
      explanation =
          'هبوط تركيزك التدريجي ($decayPct%) متوازن؛ جلسات 25 د مع راحة 6 د هي النقطة المثلى قبل انخفاض كفاءتك الذهنية.';
    } else {
      level = 'منخفض';
      recFocus = avgFirst >= 3.4 ? 40 : 35;
      recBreak = 5;
      explanation =
          'استقرار تركيزك ممتاز (${avgFirst.toStringAsFixed(1)}/4) وهبوط التعب منخفض ($decayPct%). يمكنك العمل بكتل عميقة ($recFocus د) بأمان.';
    }

    final breakdown = <String>[
      'منحنى التعب: الساعة 1 (${avgFirst.toStringAsFixed(1)}/4) ← الساعات التالية (${avgLater.toStringAsFixed(1)}/4) = هبوط $decayPct%',
      'متوسط النوم (آخر ${recentHealth.length} أيام): ${avgSleep.toStringAsFixed(1)} ساعة (تأثير: +$sleepPenalty%)',
      'العمل المتأخر (بعد 10 م): $lateNightCount ساعات • ساعات الراحة/الصحة: $restCount',
      'نسبة التشتت: ${(distractionRatio * 100).round()}% • أطول سلسلة عمل متواصل: $maxConsecutiveBlock س',
    ];

    return BurnoutReport(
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
    );
  }
}
