import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';

enum QuestCategory {
  pomoCount,
  focusMinutes,
  deepSession,
  hardMode,
  journal,
  goalLink,
  timeOfDay,
}

class DailyQuest {
  final String id;
  final String title;
  final String subtitle;
  final String emoji;
  final QuestCategory category;
  final int target;
  final int current;
  final int xpReward;
  final bool claimed;

  const DailyQuest({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.emoji,
    required this.category,
    required this.target,
    required this.current,
    required this.xpReward,
    this.claimed = false,
  });

  bool get completed => current >= target;
  double get progress => target <= 0 ? 1.0 : (current / target).clamp(0.0, 1.0);
}

class _QuestTemplate {
  final String id;
  final String title;
  final String subtitle;
  final String emoji;
  final QuestCategory category;
  final int target;
  final int xpReward;

  const _QuestTemplate({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.emoji,
    required this.category,
    required this.target,
    required this.xpReward,
  });
}

/// Generates 3 realistic, varied daily quests per day from an 18-quest pool,
/// avoiding any repetition from yesterday and bounding targets to healthy,
/// achievable limits (never absurd multi-hour grinds).
class DailyQuestService {
  static const String _claimedPrefsKey = 'saaty_daily_quests_claimed_v1';

  static const List<_QuestTemplate> _pool = [
    // Pomodoro count (1..3 sessions — realistic)
    _QuestTemplate(
      id: 'pomo_1',
      title: 'بداية قوية',
      subtitle: 'أكمل جلسة بومودورو واحدة اليوم',
      emoji: '🍅',
      category: QuestCategory.pomoCount,
      target: 1,
      xpReward: 25,
    ),
    _QuestTemplate(
      id: 'pomo_2',
      title: 'ثنائي التركيز',
      subtitle: 'أكمل جلستَي بومودورو اليوم',
      emoji: '⚡',
      category: QuestCategory.pomoCount,
      target: 2,
      xpReward: 45,
    ),
    _QuestTemplate(
      id: 'pomo_3',
      title: 'ثلاثية الإنجاز',
      subtitle: 'أكمل 3 جلسات بومودورو اليوم',
      emoji: '🔥',
      category: QuestCategory.pomoCount,
      target: 3,
      xpReward: 70,
    ),

    // Total focus minutes (25..90 min — realistic)
    _QuestTemplate(
      id: 'min_30',
      title: 'نصف ساعة صافية',
      subtitle: 'اجمع 30 دقيقة تركيز حقيقي اليوم',
      emoji: '⏱️',
      category: QuestCategory.focusMinutes,
      target: 30,
      xpReward: 30,
    ),
    _QuestTemplate(
      id: 'min_50',
      title: 'تركيز متزن',
      subtitle: 'اجمع 50 دقيقة تركيز حقيقي اليوم',
      emoji: '🎯',
      category: QuestCategory.focusMinutes,
      target: 50,
      xpReward: 50,
    ),
    _QuestTemplate(
      id: 'min_75',
      title: 'ساعة وربع إنجاز',
      subtitle: 'اجمع 75 دقيقة تركيز حقيقي اليوم',
      emoji: '🚀',
      category: QuestCategory.focusMinutes,
      target: 75,
      xpReward: 75,
    ),
    _QuestTemplate(
      id: 'min_90',
      title: 'جلسة الأبطال',
      subtitle: 'اجمع 90 دقيقة تركيز حقيقي اليوم',
      emoji: '🏆',
      category: QuestCategory.focusMinutes,
      target: 90,
      xpReward: 95,
    ),

    // Single deep session (30 or 45 min)
    _QuestTemplate(
      id: 'deep_30',
      title: 'غوص عميق',
      subtitle: 'أنهِ جلسة واحدة مدتها 30 دقيقة على الأقل',
      emoji: '🌊',
      category: QuestCategory.deepSession,
      target: 30,
      xpReward: 45,
    ),
    _QuestTemplate(
      id: 'deep_45',
      title: 'تركيز فولاذي',
      subtitle: 'أنهِ جلسة واحدة مدتها 45 دقيقة على الأقل',
      emoji: '💎',
      category: QuestCategory.deepSession,
      target: 45,
      xpReward: 65,
    ),

    // Hard Mode (1..2 sessions)
    _QuestTemplate(
      id: 'hard_1',
      title: 'بلا تشتيت',
      subtitle: 'أكمل جلسة واحدة بالوضع الصارم 🔒',
      emoji: '🔒',
      category: QuestCategory.hardMode,
      target: 1,
      xpReward: 55,
    ),
    _QuestTemplate(
      id: 'hard_2',
      title: 'انضباط تام',
      subtitle: 'أكمل جلستين بالوضع الصارم 🔒',
      emoji: '🛡️',
      category: QuestCategory.hardMode,
      target: 2,
      xpReward: 90,
    ),

    // Journal check-ins (1..4 hours)
    _QuestTemplate(
      id: 'journal_1',
      title: 'دوّن ساعتك',
      subtitle: 'سجّل فترة واحدة في الجورنال اليوم',
      emoji: '📝',
      category: QuestCategory.journal,
      target: 1,
      xpReward: 25,
    ),
    _QuestTemplate(
      id: 'journal_3',
      title: 'متابع ليومك',
      subtitle: 'سجّل 3 فترات في الجورنال اليوم',
      emoji: '📖',
      category: QuestCategory.journal,
      target: 3,
      xpReward: 45,
    ),
    _QuestTemplate(
      id: 'journal_4',
      title: 'يوم موثّق',
      subtitle: 'سجّل 4 فترات في الجورنال اليوم',
      emoji: '✨',
      category: QuestCategory.journal,
      target: 4,
      xpReward: 60,
    ),

    // Goal & Subtask linked focus
    _QuestTemplate(
      id: 'goal_link_1',
      title: 'خطوة نحو الهدف',
      subtitle: 'أنهِ جلسة بومودورو مرتبطة بأحد أهدافك',
      emoji: '🚩',
      category: QuestCategory.goalLink,
      target: 1,
      xpReward: 35,
    ),
    _QuestTemplate(
      id: 'subtask_link_1',
      title: 'إنجاز خطوة فرعية',
      subtitle: 'أنهِ جلسة بومودورو مرتبطة بخطوة فرعية (Subtask)',
      emoji: '✅',
      category: QuestCategory.goalLink,
      target: 1,
      xpReward: 40,
    ),

    // Time-of-day focus
    _QuestTemplate(
      id: 'morning_1',
      title: 'بداية صباحية',
      subtitle: 'أنهِ جلسة تركيز قبل الساعة 12 ظهراً',
      emoji: '🌅',
      category: QuestCategory.timeOfDay,
      target: 1,
      xpReward: 50,
    ),
    _QuestTemplate(
      id: 'evening_1',
      title: 'ختام مسائي',
      subtitle: 'أنهِ جلسة تركيز بعد الساعة 6 مساءً',
      emoji: '🌙',
      category: QuestCategory.timeOfDay,
      target: 1,
      xpReward: 45,
    ),
  ];

  static int _seedForDateKey(String dateKey) {
    var hash = 2166136261;
    for (final unit in dateKey.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash;
  }

  /// Returns the maximum realistic journal-log quest target for the user's
  /// check-in schedule so wide intervals (e.g. every 4–7 hours) never get
  /// impossible quests like "log 4 periods today".
  static int maxJournalTargetForSchedule({
    required int startHour,
    required int endHour,
    required int checkinIntervalHours,
  }) {
    final safeInterval = checkinIntervalHours.clamp(1, 12);
    final spanHours =
        (endHour >= startHour ? (endHour - startHour + 1) : 16).clamp(1, 24);
    final totalSlots = (spanHours / safeInterval).floor().clamp(1, 24);
    if (safeInterval >= 4) {
      return totalSlots >= 4 ? 2 : 1;
    }
    if (safeInterval >= 2) {
      return (totalSlots ~/ 2).clamp(1, 3);
    }
    return (totalSlots ~/ 2).clamp(1, 4);
  }

  static List<_QuestTemplate> _pickTemplatesForDate(
    String dateKey, {
    Set<String> excludeIds = const {},
    int maxJournalTarget = 4,
  }) {
    final rng = Random(_seedForDateKey(dateKey));
    final candidates = _pool
        .where((q) => !excludeIds.contains(q.id))
        .where((q) =>
            q.category != QuestCategory.journal || q.target <= maxJournalTarget)
        .toList()
      ..shuffle(rng);

    final picked = <_QuestTemplate>[];
    final usedCategories = <QuestCategory>{};
    for (final q in candidates) {
      if (usedCategories.contains(q.category)) continue;
      picked.add(q);
      usedCategories.add(q.category);
      if (picked.length == 3) break;
    }
    return picked;
  }

  /// Builds today's 3 quests with live progress computed from today's
  /// non-manual Pomodoro sessions and journal entries.
  static List<DailyQuest> buildTodayQuests({
    required List<JournalEntry> entries,
    required List<PomodoroSession> pomodoroSessions,
    required Set<String> claimedIds,
    int startHour = 8,
    int endHour = 23,
    int checkinIntervalHours = 1,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final todayKey = formatDateKey(ref);
    final yesterdayKey = formatDateKey(ref.subtract(const Duration(days: 1)));
    final maxJournalTarget = maxJournalTargetForSchedule(
      startHour: startHour,
      endHour: endHour,
      checkinIntervalHours: checkinIntervalHours,
    );

    // Avoid repeating yesterday's 3 quests.
    final yesterdayIds = _pickTemplatesForDate(
      yesterdayKey,
      maxJournalTarget: maxJournalTarget,
    ).map((q) => q.id).toSet();
    final templates = _pickTemplatesForDate(
      todayKey,
      excludeIds: yesterdayIds,
      maxJournalTarget: maxJournalTarget,
    );

    final todayEntries = entries.where((e) => e.date == todayKey).toList();
    // Only live (non-manual) Pomodoro sessions count toward daily XP quests,
    // and only ones the user actually completed: a cancelled or abandoned row
    // must not finish a "three pomodoros" quest (#92).
    final todayLivePomos = pomodoroSessions
        .where((p) => p.date == todayKey && p.countsAsSession && !p.isManual)
        .toList();

    final pomoCount = todayLivePomos.length;
    final totalFocusMin =
        todayLivePomos.fold<int>(0, (s, p) => s + p.durationMinutes);
    final maxSingleMin = todayLivePomos.fold<int>(
      0,
      (m, p) => p.durationMinutes > m ? p.durationMinutes : m,
    );
    final hardCount = todayLivePomos.where((p) => p.hardMode).length;
    final goalLinkedCount =
        todayLivePomos.where((p) => (p.goalId ?? '').isNotEmpty).length;
    final subtaskLinkedCount =
        todayLivePomos.where((p) => (p.milestoneId ?? '').isNotEmpty).length;
    final morningCount = todayLivePomos.where((p) {
      final dt = DateTime.fromMillisecondsSinceEpoch(p.startedAt);
      return dt.hour < 12;
    }).length;
    final eveningCount = todayLivePomos.where((p) {
      final dt = DateTime.fromMillisecondsSinceEpoch(p.startedAt);
      return dt.hour >= 18;
    }).length;

    int progressFor(_QuestTemplate t) {
      switch (t.id) {
        case 'pomo_1':
        case 'pomo_2':
        case 'pomo_3':
          return pomoCount;
        case 'min_30':
        case 'min_50':
        case 'min_75':
        case 'min_90':
          return totalFocusMin;
        case 'deep_30':
        case 'deep_45':
          return maxSingleMin;
        case 'hard_1':
        case 'hard_2':
          return hardCount;
        case 'journal_1':
        case 'journal_3':
        case 'journal_4':
          return todayEntries.length;
        case 'goal_link_1':
          return goalLinkedCount;
        case 'subtask_link_1':
          return subtaskLinkedCount;
        case 'morning_1':
          return morningCount;
        case 'evening_1':
          return eveningCount;
        default:
          return 0;
      }
    }

    return templates
        .map(
          (t) => DailyQuest(
            id: t.id,
            title: t.title,
            subtitle: t.subtitle,
            emoji: t.emoji,
            category: t.category,
            target: t.target,
            current: progressFor(t).clamp(0, t.target),
            xpReward: t.xpReward,
            claimed: claimedIds.contains(t.id),
          ),
        )
        .toList();
  }

  static Future<Set<String>> loadClaimedToday({DateTime? now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_claimedPrefsKey);
      if (raw == null) return {};
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final todayKey = formatDateKey(now ?? DateTime.now());
      if (map['date'] != todayKey) return {};
      final list = map['ids'];
      if (list is List) {
        return list.whereType<String>().toSet();
      }
    } catch (_) {}
    return {};
  }

  static Future<void> markClaimedToday(String questId, {DateTime? now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final todayKey = formatDateKey(now ?? DateTime.now());
      final existing = await loadClaimedToday(now: now);
      existing.add(questId);
      await prefs.setString(
        _claimedPrefsKey,
        jsonEncode({'date': todayKey, 'ids': existing.toList()}),
      );
    } catch (_) {}
  }
}
