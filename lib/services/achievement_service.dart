import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import 'streak_service.dart';

class AchievementTier {
  final int target;
  final int xpReward;
  final String rankName;
  final String rankEmoji;
  final String? customTitle;
  final bool isMythicBigYahu;

  const AchievementTier({
    required this.target,
    required this.xpReward,
    required this.rankName,
    required this.rankEmoji,
    this.customTitle,
    this.isMythicBigYahu = false,
  });

  String get displayLabel => customTitle ?? rankName;
}

class AchievementProgress {
  final String id;
  final String title;
  final String description;
  final String emoji;
  final String unitLabel;
  final int colorValue;
  final int currentValue;
  final List<AchievementTier> tiers;
  final Set<int> claimedTierIndices;

  const AchievementProgress({
    required this.id,
    required this.title,
    required this.description,
    required this.emoji,
    required this.unitLabel,
    required this.colorValue,
    required this.currentValue,
    required this.tiers,
    required this.claimedTierIndices,
  });

  /// Number of tiers reached (0..tiers.length).
  int get unlockedCount {
    int c = 0;
    for (final t in tiers) {
      if (currentValue >= t.target) c++;
    }
    return c;
  }

  /// First unlocked tier index that has not been claimed yet, or null.
  int? get nextClaimableTierIndex {
    for (int i = 0; i < tiers.length; i++) {
      if (currentValue >= tiers[i].target && !claimedTierIndices.contains(i)) {
        return i;
      }
    }
    return null;
  }

  bool get hasClaimable => nextClaimableTierIndex != null;
  bool get allCompleted => unlockedCount >= tiers.length;
  bool get isBigYahuTrack => tiers.any((t) => t.isMythicBigYahu);

  /// Active tier being displayed (either next claimable, next locked, or final).
  int get displayTierIndex {
    final claimable = nextClaimableTierIndex;
    if (claimable != null) return claimable;
    if (unlockedCount < tiers.length) return unlockedCount;
    return tiers.length - 1;
  }

  AchievementTier get displayTier => tiers[displayTierIndex];

  double get displayProgress {
    final target = displayTier.target;
    if (target <= 0) return 1.0;
    return (currentValue / target).clamp(0.0, 1.0);
  }
}

class AchievementService {
  static const String _claimedPrefsKey = 'saaty_claimed_achievements_v1';

  static List<AchievementTier> _tiers(int t1, int t2, int t3, int t4) => [
        AchievementTier(target: t1, xpReward: 150, rankName: 'برونزي', rankEmoji: '🥉'),
        AchievementTier(target: t2, xpReward: 350, rankName: 'فضي', rankEmoji: '🥈'),
        AchievementTier(target: t3, xpReward: 750, rankName: 'ذهبي', rankEmoji: '🥇'),
        AchievementTier(target: t4, xpReward: 1500, rankName: 'ماسي', rankEmoji: '💎'),
      ];

  static List<AchievementTier> _bigYahuFocusTiers() => const [
        AchievementTier(
          target: 300, // 5 hours
          xpReward: 200,
          rankName: 'برونزي',
          rankEmoji: '🥉',
          customTitle: 'انطلاقة قوية',
        ),
        AchievementTier(
          target: 1500, // 25 hours
          xpReward: 600,
          rankName: 'فضي',
          rankEmoji: '🥈',
          customTitle: 'Glued to the Chair',
        ),
        AchievementTier(
          target: 6000, // 100 hours
          xpReward: 1500,
          rankName: 'ذهبي',
          rankEmoji: '🥇',
          customTitle: 'Starter Member',
        ),
        AchievementTier(
          target: 18000, // 300 hours — strongest mythic achievement in Saaty!
          xpReward: 5000,
          rankName: 'أسطوري',
          rankEmoji: '💎',
          customTitle: 'Big yahu',
          isMythicBigYahu: true,
        ),
      ];

  static Future<Set<String>> loadClaimedKeys() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_claimedPrefsKey) ?? const []).toSet();
    } catch (_) {
      return {};
    }
  }

  static Future<Set<String>> markTierClaimed(String achievementId, int tierIndex) async {
    final key = '$achievementId:$tierIndex';
    final existing = await loadClaimedKeys();
    existing.add(key);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_claimedPrefsKey, existing.toList());
    } catch (_) {}
    return existing;
  }

  static List<AchievementProgress> compute({
    required StreakSummary summary,
    required AppSettings settings,
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required List<PomodoroSession> pomodoroSessions,
    required Set<String> claimedKeys,
  }) {
    // A cancelled or abandoned row earned no XP and credited no goal, so it
    // cannot unlock an achievement or add focus minutes (#92).
    final livePomos = pomodoroSessions
        .where((p) => p.countsAsSession && !p.isManual)
        .toList();
    final totalPomoCount =
        settings.totalPomodoros > livePomos.length ? settings.totalPomodoros : livePomos.length;
    final totalFocusMinutes = livePomos.fold<int>(0, (s, p) => s + p.durationMinutes);
    final hardModeCount = livePomos.where((p) => p.hardMode).length;
    final deepSessionCount = livePomos.where((p) => p.durationMinutes >= 45).length;
    final completedMilestones = goals.fold<int>(
      0,
      (s, g) => s + g.milestones.where((m) => m.done).length,
    );

    final earlyEntries = entries.where((e) => e.hour >= 4 && e.hour < 9).length;
    final earlyPomos = livePomos.where((p) {
      final h = DateTime.fromMillisecondsSinceEpoch(p.startedAt).hour;
      return h >= 4 && h < 9;
    }).length;
    final earlyBirdCount = earlyEntries + earlyPomos;

    final nightEntries = entries.where((e) => e.hour >= 21 || e.hour < 3).length;
    final nightPomos = livePomos.where((p) {
      final h = DateTime.fromMillisecondsSinceEpoch(p.startedAt).hour;
      return h >= 21 || h < 3;
    }).length;
    final nightOwlCount = nightEntries + nightPomos;

    final distinctCategories = entries
        .map((e) => e.category.trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .length;

    final activeDays = <String>{
      ...entries.map((e) => e.date),
      ...pomodoroSessions.where((p) => p.countsAsSession).map((p) => p.date),
    }.length;

    final ownedCount = settings.ownedShopItems.length;

    Set<int> claimedFor(String id) {
      final res = <int>{};
      for (int i = 0; i < 4; i++) {
        if (claimedKeys.contains('$id:$i')) res.add(i);
      }
      return res;
    }

    return [
      // Featured first: Total Focus Minutes culminating in 300h Big yahu!
      AchievementProgress(
        id: 'deep_minutes',
        title: 'إجمالي التركيز',
        description: 'انطلاقة قوية ⬅ Glued to the Chair ⬅ Starter Member ⬅ Big yahu (300 ساعة)',
        emoji: '⏱️',
        unitLabel: 'دقيقة',
        colorValue: 0xFF0038B8,
        currentValue: totalFocusMinutes,
        tiers: _bigYahuFocusTiers(),
        claimedTierIndices: claimedFor('deep_minutes'),
      ),
      AchievementProgress(
        id: 'streak_flame',
        title: 'نَفَس طويل',
        description: 'حافظ على أطول سلسلة أيام متتالية بدون انقطاع',
        emoji: '🔥',
        unitLabel: 'يوم',
        colorValue: 0xFFFF9600,
        currentValue: summary.longestStreak,
        tiers: _tiers(3, 7, 14, 30),
        claimedTierIndices: claimedFor('streak_flame'),
      ),
      AchievementProgress(
        id: 'pomo_master',
        title: 'سيد الوقت',
        description: 'أكمل جلسات تركيز بومودورو حقيقية',
        emoji: '🍅',
        unitLabel: 'جلسة',
        colorValue: 0xFFEF4444,
        currentValue: totalPomoCount,
        tiers: _tiers(5, 20, 50, 120),
        claimedTierIndices: claimedFor('pomo_master'),
      ),
      AchievementProgress(
        id: 'strict_guard',
        title: 'بلا تشتيت',
        description: 'أنهِ جلسات تركيز بالوضع الصارم بدون خروج',
        emoji: '🛡️',
        unitLabel: 'جلسة',
        colorValue: 0xFF7C3AED,
        currentValue: hardModeCount,
        tiers: _tiers(2, 10, 25, 60),
        claimedTierIndices: claimedFor('strict_guard'),
      ),
      AchievementProgress(
        id: 'journal_chronicler',
        title: 'راوي اليوميات',
        description: 'سجّل ساعات إنجازك في الجورنال اليومي',
        emoji: '📝',
        unitLabel: 'ساعة',
        colorValue: 0xFF0284C7,
        currentValue: entries.length,
        tiers: _tiers(10, 50, 150, 400),
        claimedTierIndices: claimedFor('journal_chronicler'),
      ),
      AchievementProgress(
        id: 'goal_sniper',
        title: 'خطوة بخطوة',
        description: 'أتمّ المراحل (Milestones) داخل أهدافك',
        emoji: '🎯',
        unitLabel: 'مرحلة',
        colorValue: 0xFF16A34A,
        currentValue: completedMilestones,
        tiers: _tiers(3, 10, 25, 60),
        claimedTierIndices: claimedFor('goal_sniper'),
      ),
      AchievementProgress(
        id: 'early_bird',
        title: 'عصفور الفجر',
        description: 'سجّل ساعات أو جلسات تركيز قبل 9 صباحاً',
        emoji: '🌅',
        unitLabel: 'مرة',
        colorValue: 0xFFF59E0B,
        currentValue: earlyBirdCount,
        tiers: _tiers(3, 10, 25, 50),
        claimedTierIndices: claimedFor('early_bird'),
      ),
      AchievementProgress(
        id: 'night_owl',
        title: 'بومة الليل',
        description: 'أنجز ساعات أو جلسات تركيز بعد 9 مساءً',
        emoji: '🦉',
        unitLabel: 'مرة',
        colorValue: 0xFF4F46E5,
        currentValue: nightOwlCount,
        tiers: _tiers(3, 10, 25, 50),
        claimedTierIndices: claimedFor('night_owl'),
      ),
      AchievementProgress(
        id: 'focus_marathon',
        title: 'ماراثون التركيز',
        description: 'أكمل جلسات طويلة 45 دقيقة فأكثر',
        emoji: '⚡',
        unitLabel: 'جلسة',
        colorValue: 0xFFEA580C,
        currentValue: deepSessionCount,
        tiers: _tiers(2, 8, 20, 50),
        claimedTierIndices: claimedFor('focus_marathon'),
      ),
      AchievementProgress(
        id: 'life_balance',
        title: 'متوازن الحياة',
        description: 'سجّل إنجازاتك في تصنيفات مختلفة ومتنوعة',
        emoji: '🌈',
        unitLabel: 'تصنيف',
        colorValue: 0xFFEC4899,
        currentValue: distinctCategories,
        tiers: _tiers(3, 5, 7, 10),
        claimedTierIndices: claimedFor('life_balance'),
      ),
      AchievementProgress(
        id: 'active_ambassador',
        title: 'زبون دائم',
        description: 'اجمع أياماً نشطة على مدار رحلتك مع ساعتي',
        emoji: '☕',
        unitLabel: 'يوم',
        colorValue: 0xFF0EA5E9,
        currentValue: activeDays,
        tiers: _tiers(5, 15, 45, 100),
        claimedTierIndices: claimedFor('active_ambassador'),
      ),
      AchievementProgress(
        id: 'treasure_collector',
        title: 'جامع الكنوز',
        description: 'افتح ثيمات وإكسسوارات وأعلام من المتجر',
        emoji: '👑',
        unitLabel: 'عنصر',
        colorValue: 0xFFD97706,
        currentValue: ownedCount,
        tiers: _tiers(1, 3, 6, 12),
        claimedTierIndices: claimedFor('treasure_collector'),
      ),
    ];
  }
}
