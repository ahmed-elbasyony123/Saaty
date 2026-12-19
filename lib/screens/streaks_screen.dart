import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/app_models.dart';
import '../widgets/saaty_lottie.dart';
import '../widgets/tactile_button.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/haptic_service.dart';
import '../services/social_league_service.dart';
import '../services/daily_quest_service.dart';
import '../services/achievement_service.dart';
import '../services/streak_service.dart';
import '../widgets/saaty_cutscene_overlay.dart';
import '../widgets/big_yahu_cutscene.dart';
import '../widgets/streak_celebration_dialog.dart';

class StreaksScreen extends StatefulWidget {
  final StreakSummary summary;
  final AppSettings settings;
  final int totalLoggedHours;
  final List<JournalEntry> entries;
  final List<Goal> goals;
  final List<PomodoroSession> pomodoroSessions;
  final ValueChanged<int> onClaimChestXp;
  final bool isActive;
  final VoidCallback? onOpenShop;
  final VoidCallback? onOpenFocusRooms;
  final VoidCallback? onLeagueOpened;
  final List<DailyQuest> dailyQuests;
  final ValueChanged<DailyQuest>? onClaimDailyQuest;
  final bool canRepairStreak;
  final Future<void> Function()? onRepairStreak;

  const StreaksScreen({
    super.key,
    required this.summary,
    required this.settings,
    required this.totalLoggedHours,
    this.entries = const [],
    this.goals = const [],
    this.pomodoroSessions = const [],
    required this.onClaimChestXp,
    this.isActive = true,
    this.onOpenShop,
    this.onOpenFocusRooms,
    this.onLeagueOpened,
    this.dailyQuests = const [],
    this.onClaimDailyQuest,
    this.canRepairStreak = false,
    this.onRepairStreak,
  });

  @override
  State<StreaksScreen> createState() => _StreaksScreenState();
}

class _StreaksScreenState extends State<StreaksScreen>
    with SingleTickerProviderStateMixin {
  int _subTab = 0; // 0: المسار والسلسلة | 1: الدوري (Leaderboard)
  late AnimationController _flameCtrl;
  static const String _chestsPrefsKey = 'saaty_claimed_chests_v1';
  static const String _friendQuestWeekKey = 'saaty_friend_quest_week_v1';
  final Set<int> _claimedChests = {};
  Set<String> _claimedAchievementKeys = {};
  int _achFilter = 0; // 0: الكل | 1: جاهز للاستلام | 2: مكتمل
  final GlobalKey _bigYahuBadgeKey = GlobalKey();
  List<LeaderboardPlayer>? _livePlayers;
  bool _loadingLeague = false;
  bool _questClaimed = false;

  static const _duoOrange = Color(0xFFFF9600);
  static const _duoOrangeDark = Color(0xFFE07B00);
  static const _duoGreen = Color(0xFF58CC02);
  static const _duoGreenDark = Color(0xFF46A302);
  static const _duoBlue = Color(0xFF1CB0F6);
  static const _duoGold = Color(0xFFFFC800);

  @override
  void initState() {
    super.initState();
    _loadClaimedRewards();
    _loadClaimedAchievements();
    _loadLiveLeague();
    _flameCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }


  Future<void> _loadClaimedAchievements() async {
    final loaded = await AchievementService.loadClaimedKeys();
    if (mounted) {
      setState(() => _claimedAchievementKeys = loaded);
    }
  }

  Future<void> _claimAchievementTier(AchievementProgress ach, int tierIndex) async {
    final tier = ach.tiers[tierIndex];
    HapticService.success();
    final updated = await AchievementService.markTierClaimed(ach.id, tierIndex);
    if (mounted) {
      setState(() => _claimedAchievementKeys = updated);
    }
    widget.onClaimChestXp(tier.xpReward);
    if (mounted) {
      if (tier.isMythicBigYahu) {
        Offset? targetCenter;
        final box = _bigYahuBadgeKey.currentContext?.findRenderObject() as RenderBox?;
        if (box != null) {
          targetCenter = box.localToGlobal(box.size.center(Offset.zero));
        }
        await BigYahuCutsceneOverlay.show(
          context,
          badgeTargetGlobalCenter: targetCenter,
        );
      } else {
        await SaatyCutsceneOverlay.showTreasureChest(
          context,
          title: '${ach.emoji} ${ach.title} (${tier.displayLabel} ${tier.rankEmoji})',
          xpEarned: tier.xpReward,
          accessoryKey: widget.settings.mascotAccessory,
        );
      }
    }
  }

  String _currentWeekKey() {
    final now = DateTime.now();
    final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays + 1;
    final week = ((dayOfYear - now.weekday + 10) / 7).floor();
    return '${now.year}-W$week';
  }

  Future<void> _loadClaimedRewards() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedChests = prefs.getStringList(_chestsPrefsKey) ?? const [];
      final savedWeek = prefs.getString(_friendQuestWeekKey);
      if (!mounted) return;
      setState(() {
        for (final item in savedChests) {
          final parsed = int.tryParse(item);
          if (parsed != null) _claimedChests.add(parsed);
        }
        _questClaimed = savedWeek == _currentWeekKey();
      });
    } catch (_) {}
  }

  Future<void> _persistClaimedChest(int idx) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _chestsPrefsKey,
        _claimedChests.map((e) => e.toString()).toList(),
      );
    } catch (_) {}
  }

  Future<void> _persistFriendQuestClaimed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_friendQuestWeekKey, _currentWeekKey());
    } catch (_) {}
  }

  Future<void> _loadLiveLeague() async {
    setState(() => _loadingLeague = true);
    final list = await SocialLeagueService.fetchLiveLeaderboard(
      settings: widget.settings,
      userXp: widget.summary.weeklyXp,
      userStreak: widget.summary.currentStreak,
    );
    if (mounted) {
      setState(() {
        _livePlayers = list;
        _loadingLeague = false;
      });
    }
  }

  @override
  void didUpdateWidget(covariant StreaksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Opening the League tab refreshes the user's XP and ranking.
    if (widget.isActive && !oldWidget.isActive && _subTab == 1) {
      _loadLiveLeague();
      widget.onLeagueOpened?.call();
    } else if (_subTab == 1 &&
        (widget.summary.weeklyXp != oldWidget.summary.weeklyXp) &&
        widget.isActive) {
      _loadLiveLeague();
    }
  }

  @override
  void dispose() {
    _flameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final achievements = AchievementService.compute(
      summary: widget.summary,
      settings: widget.settings,
      entries: widget.entries,
      goals: widget.goals,
      pomodoroSessions: widget.pomodoroSessions,
      claimedKeys: _claimedAchievementKeys,
    );
    final claimableAchCount = achievements.where((a) => a.hasClaimable).length;
    final players = _livePlayers ??
        StreakService.buildWeeklyLeaderboard(
          userName: widget.settings.displayName,
          avatarEmoji: widget.settings.avatarEmoji,
          userXp: widget.summary.weeklyXp,
          userStreak: widget.summary.currentStreak,
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (widget.onOpenShop != null || widget.onOpenFocusRooms != null) ...[
          Row(
            children: [
              if (widget.onOpenShop != null)
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: widget.onOpenShop,
                      icon: const Icon(Icons.storefront_rounded, size: 18),
                      label: const Text('متجر الـ XP'),
                    ),
                  ),
                ),
              if (widget.onOpenShop != null && widget.onOpenFocusRooms != null)
                const SizedBox(width: 8),
              if (widget.onOpenFocusRooms != null)
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: widget.onOpenFocusRooms,
                      icon: const Icon(Icons.groups_rounded, size: 18),
                      label: const Text('غرف التركيز'),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        // Duolingo-style Sub-Tab Switcher
        SegmentedButton<int>(
          segments: [
            const ButtonSegment(
              value: 0,
              icon: Icon(Icons.local_fire_department_rounded),
              label: Text('السلسلة'),
            ),
            ButtonSegment(
              value: 2,
              icon: const Icon(Icons.military_tech_rounded),
              label: Text(
                claimableAchCount > 0 ? 'الإنجازات ($claimableAchCount)' : 'الإنجازات',
              ),
            ),
            const ButtonSegment(
              value: 1,
              icon: Icon(Icons.emoji_events_rounded),
              label: Text('الدوري'),
            ),
          ],
          selected: {_subTab},
          onSelectionChanged: (s) {
            HapticService.select();
            setState(() => _subTab = s.first);
            if (s.first == 1) {
              _loadLiveLeague();
              widget.onLeagueOpened?.call();
            }
          },
        ),
        const SizedBox(height: 16),

        if (_subTab == 0) ...[
          // Hero Animated Streak Banner (Duolingo Orange 3D Card)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF9600), Color(0xFFFF6B00)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(24),
              border: const Border(
                bottom: BorderSide(color: _duoOrangeDark, width: 5),
              ),
            ),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _flameCtrl,
                  builder: (_, child) {
                    final scale = 0.95 + (_flameCtrl.value * 0.12);
                    return Transform.scale(scale: scale, child: child);
                  },
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.22),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.local_fire_department_rounded,
                      color: Colors.white,
                      size: 46,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.summary.currentStreak} أيام متتالية',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'أطول سلسلة: ${widget.summary.longestStreak} أيام • ${widget.summary.totalXp} XP ⚡',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.92),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _duoBlue,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '❄️ ${widget.settings.streakFreezes} تجميد سلسلة',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () {
                              HapticService.tap();
                              SaatyCutsceneOverlay.showShowcaseSheet(
                                context,
                                currentStreak: widget.summary.currentStreak == 0
                                    ? 14
                                    : widget.summary.currentStreak,
                                accessoryKey: widget.settings.mascotAccessory,
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.25),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                '🎬 معاينة مشاهد ساعو',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (widget.canRepairStreak && widget.onRepairStreak != null) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFFF59E0B),
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.build_circle_rounded,
                        color: Color(0xFFB45309),
                        size: 24,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'فاتك يوم أمس؟ أصلح سلسلتك مجاناً!',
                          style: TextStyle(
                            color: Color(0xFF78350F),
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'لديك إصلاح مجاني واحد كل شهر لاستعادة سلسلتك دون فقدان تقدمك.',
                    style: TextStyle(
                      color: Color(0xFF92400E),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFD97706),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        HapticService.medium();
                        await widget.onRepairStreak!();
                        if (context.mounted) {
                          SaatyCutsceneOverlay.showStreakRepair(
                            context,
                            restoredStreakDays:
                                widget.summary.currentStreak + 1,
                            accessoryKey: widget.settings.mascotAccessory,
                          );
                        }
                      },
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                      label: const Text('إصلاح السلسلة الآن 🛠️'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Level & 8-League Progression Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: cs.outlineVariant, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'المستوى ${widget.summary.level}',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${widget.summary.leagueEmoji} ${widget.summary.leagueName}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const Spacer(),
                    if (widget.summary.streakMultiplier > 1.0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _duoOrange.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '×${widget.summary.streakMultiplier.toStringAsFixed(2)} XP',
                          style: const TextStyle(
                            color: _duoOrangeDark,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: widget.summary.levelProgress,
                    minHeight: 10,
                    backgroundColor: cs.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${widget.summary.currentLevelXp} / ${widget.summary.nextLevelXpRequired} XP للمستوى التالي',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (widget.summary.nextLeagueName != null)
                      Text(
                        'باقي ${widget.summary.xpToNextLeague} XP لـ ${widget.summary.nextLeagueName}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.primary,
                        ),
                      )
                    else
                      Text(
                        'أعلى دوري! 👑',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.primary,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Daily Quests Card
          if (widget.dailyQuests.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: cs.outlineVariant, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        '🎯 مهام اليوم المتجددة',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _duoGold.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${widget.dailyQuests.where((q) => q.completed).length}/${widget.dailyQuests.length} مكتمل',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFB45309),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...widget.dailyQuests.map((q) {
                    final done = q.completed;
                    final claimed = q.claimed;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: claimed
                            ? _duoGreen.withOpacity(0.08)
                            : cs.surfaceContainerHighest.withOpacity(0.45),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: done && !claimed
                              ? _duoGold
                              : (claimed
                                  ? _duoGreen.withOpacity(0.45)
                                  : cs.outlineVariant),
                          width: done && !claimed ? 1.6 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(q.emoji, style: const TextStyle(fontSize: 22)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      q.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      q.subtitle,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (claimed)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _duoGreen.withOpacity(0.16),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'تم الاستلام ✓',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: _duoGreenDark,
                                    ),
                                  ),
                                )
                              else if (done)
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _duoGold,
                                    foregroundColor: Colors.black87,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: widget.onClaimDailyQuest == null
                                      ? null
                                      : () => widget.onClaimDailyQuest!(q),
                                  child: Text(
                                    '+${q.xpReward} XP',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12,
                                    ),
                                  ),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cs.primaryContainer.withOpacity(0.6),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '+${q.xpReward} XP',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: cs.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: LinearProgressIndicator(
                                    value: q.progress,
                                    minHeight: 7,
                                    backgroundColor: cs.outlineVariant
                                        .withOpacity(0.45),
                                    color: done ? _duoGreen : _duoBlue,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${q.current}/${q.target}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 7-Day Weekly Streak Track
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: cs.outlineVariant, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'مسار الأسبوع الحالي',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(7, (i) {
                    final done = widget.summary.last7DaysCompleted[i];
                    final isToday = i == 6;
                    return Column(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 350),
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: done
                                ? _duoOrange
                                : isToday
                                    ? _duoOrange.withOpacity(0.15)
                                    : cs.surfaceContainerHighest,
                            border: isToday && !done
                                ? Border.all(color: _duoOrange, width: 2.5)
                                : null,
                          ),
                          child: Icon(
                            done
                                ? Icons.local_fire_department_rounded
                                : Icons.circle_outlined,
                            color: done ? Colors.white : cs.outline,
                            size: done ? 22 : 16,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.summary.last7DaysLabels[i],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight:
                                isToday ? FontWeight.bold : FontWeight.normal,
                            color: isToday ? _duoOrange : cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // v5.0 Friend Quest Card (Shared Weekly Challenge)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: _duoGreen.withOpacity(0.6), width: 1.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('🤝', style: TextStyle(fontSize: 22)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.settings.friendQuestPartner.trim().isEmpty
                            ? 'تحدي الأصدقاء'
                            : 'تحدي الأصدقاء مع ${widget.settings.friendQuestPartner}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'دعوة صديق',
                      onPressed: () {
                        HapticService.tap();
                        Share.share(
                          'انضم معي لتحدي الأسبوع في تطبيق ساعتي! كود التحدي: ${widget.settings.friendQuestCode}',
                        );
                      },
                      icon: const Icon(Icons.share_outlined, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'الهدف المشترك: ${widget.settings.friendQuestTargetHours} ساعة تركيز هذا الأسبوع (أنت: ${widget.totalLoggedHours} س)',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: (widget.totalLoggedHours /
                          widget.settings.friendQuestTargetHours)
                      .clamp(0.0, 1.0),
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(10),
                  color: _duoGreen,
                ),
                const SizedBox(height: 10),
                if (widget.totalLoggedHours >=
                        widget.settings.friendQuestTargetHours &&
                    !_questClaimed)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        HapticService.success();
                        setState(() => _questClaimed = true);
                        _persistFriendQuestClaimed();
                        widget.onClaimChestXp(150);
                        SaatyCutsceneOverlay.showTreasureChest(
                          context,
                          xpEarned: 150,
                          accessoryKey: widget.settings.mascotAccessory,
                        );
                      },
                      style: FilledButton.styleFrom(backgroundColor: _duoGreen),
                      child: const Text('استلم مكافأة تحدي الأصدقاء +150 XP 🎁'),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Duolingo Winding Zigzag Milestone Track!
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'مسار الإنجازات',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
            ),
          ),
          const SizedBox(height: 12),
          _buildWindingTrack(context),
        ] else if (_subTab == 2) ...[
          _buildAchievementsSection(context, achievements),
        ] else ...[
          // Duolingo Weekly League Leaderboard
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF58CC02), Color(0xFF3FA300)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(24),
              border: const Border(
                bottom: BorderSide(color: _duoGreenDark, width: 5),
              ),
            ),
            child: Row(
              children: [
                Text(
                  widget.summary.leagueEmoji,
                  style: const TextStyle(fontSize: 44),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.summary.leagueName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'أعلى 3 متسابقين يصعدون للدوري التالي هذا الأسبوع!',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.92),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _loadingLeague ? null : _loadLiveLeague,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(_loadingLeague ? 'جاري التحديث...' : 'تحديث الدوري الحي'),
            ),
          ),
          if (widget.settings.supabaseUrl.trim().isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'سجّل الدخول من الإعدادات عشان تنضم للدوري الجماعي. حالياً يظهر حسابك فقط.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 4),
          ...List.generate(players.length, (idx) {
            final p = players[idx];
            final rank = idx + 1;
            final isPromotion = rank <= 3;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: p.isCurrentUser
                    ? _duoGreen.withOpacity(0.14)
                    : cs.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: p.isCurrentUser ? _duoGreen : cs.outlineVariant,
                  width: p.isCurrentUser ? 2.2 : 1.2,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Text(
                      rank == 1
                          ? '🥇'
                          : rank == 2
                              ? '🥈'
                              : rank == 3
                                  ? '🥉'
                                  : '$rank',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: rank <= 3 ? 20 : 15,
                        fontWeight: FontWeight.w800,
                        color: isPromotion ? _duoGreen : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: cs.surfaceContainerHighest,
                    child: Text(p.avatarEmoji,
                        style: const TextStyle(fontSize: 20)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.isCurrentUser ? (p.name.trim() == 'أنت' ? 'أنت' : '${p.name} (أنت)') : p.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '🔥 سلسلة ${p.streakDays} أيام',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _duoGold.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${p.xp} XP',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFB45309),
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildWindingTrack(BuildContext context) {
    final milestones = [
      {'title': 'البداية القوية', 'req': 1, 'unit': 'يوم', 'isChest': false, 'val': widget.summary.currentStreak},
      {'title': 'سلسلة 3 أيام', 'req': 3, 'unit': 'أيام', 'isChest': false, 'val': widget.summary.currentStreak},
      {'title': 'صندوق مكافأة +50 XP', 'req': 3, 'unit': 'ساعات', 'isChest': true, 'val': widget.totalLoggedHours},
      {'title': 'أسبوع التزام كامل', 'req': 7, 'unit': 'أيام', 'isChest': false, 'val': widget.summary.longestStreak},
      {'title': 'بطل الـ 15 ساعة', 'req': 15, 'unit': 'ساعة', 'isChest': false, 'val': widget.totalLoggedHours},
      {'title': 'صندوق الأسطورة +100 XP', 'req': 30, 'unit': 'ساعة', 'isChest': true, 'val': widget.totalLoggedHours},
    ];

    final alignments = [0.0, -0.45, -0.2, 0.45, 0.25, 0.0];
    int firstIncompleteIdx = milestones.indexWhere(
      (m) => (m['val'] as int) < (m['req'] as int),
    );
    if (firstIncompleteIdx == -1) firstIncompleteIdx = milestones.length - 1;

    return Column(
      children: List.generate(milestones.length, (i) {
        final m = milestones[i];
        final req = m['req'] as int;
        final val = m['val'] as int;
        final unlocked = val >= req;
        final isActive = i == firstIncompleteIdx;
        final isChest = m['isChest'] as bool;
        final claimed = _claimedChests.contains(i);

        final bgColor = unlocked
            ? (isChest ? _duoGold : _duoGreen)
            : isActive
                ? _duoOrange
                : Colors.grey.shade400;
        final borderBottomColor = unlocked
            ? (isChest ? const Color(0xFFD97706) : _duoGreenDark)
            : isActive
                ? _duoOrangeDark
                : Colors.grey.shade600;

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Align(
            alignment: Alignment(alignments[i % alignments.length], 0),
            child: Column(
              children: [
                if (isActive)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: _duoOrange,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'هدفك الحالي 👇',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                GestureDetector(
                  onTap: () {
                    if (isChest && unlocked && !claimed) {
                      HapticService.success();
                      setState(() => _claimedChests.add(i));
                      _persistClaimedChest(i);
                      final reward = i == 2 ? 50 : 100;
                      widget.onClaimChestXp(reward);
                      SaatyCutsceneOverlay.showTreasureChest(
                        context,
                        xpEarned: reward,
                        accessoryKey: widget.settings.mascotAccessory,
                      );
                    }
                  },
                  child: Container(
                    width: 76,
                    height: 72,
                    decoration: BoxDecoration(
                      color: bgColor,
                      shape: BoxShape.circle,
                      border: Border(
                        bottom: BorderSide(color: borderBottomColor, width: 6),
                      ),
                      boxShadow: isActive
                          ? [
                              BoxShadow(
                                color: _duoOrange.withOpacity(0.45),
                                blurRadius: 16,
                                spreadRadius: 2,
                              ),
                            ]
                          : null,
                    ),
                    child: Icon(
                      isChest
                          ? (claimed
                              ? Icons.check_circle
                              : Icons.card_giftcard_rounded)
                          : unlocked
                              ? Icons.star_rounded
                              : Icons.lock_outline_rounded,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  m['title'] as String,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '${val.clamp(0, req)} / $req ${m['unit']}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildAchievementsSection(
    BuildContext context,
    List<AchievementProgress> achievements,
  ) {
    final cs = Theme.of(context).colorScheme;
    final totalTiers = achievements.fold<int>(0, (s, a) => s + a.tiers.length);
    final unlockedTiers = achievements.fold<int>(0, (s, a) => s + a.unlockedCount);
    final claimableList = achievements.where((a) => a.hasClaimable).toList();
    final filtered = switch (_achFilter) {
      1 => claimableList,
      2 => achievements.where((a) => a.allCompleted).toList(),
      _ => achievements,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(24),
            border: const Border(
              bottom: BorderSide(color: Color(0xFF3730A3), width: 5),
            ),
          ),
          child: Row(
            children: [
              SaatyLottie(
                assetName: 'mascot_proud.json',
                size: 74,
                accessoryKey: widget.settings.mascotAccessory,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'لوحة الإنجازات والأوسمة 🏆',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'فتحت $unlockedTiers من أصل $totalTiers شارة • ${claimableList.length} مكافأة جاهزة للاستلام',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.92),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: totalTiers == 0 ? 0 : unlockedTiers / totalTiers,
                        minHeight: 8,
                        backgroundColor: Colors.white.withOpacity(0.22),
                        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFFC800)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text('الكل (${achievements.length})'),
              selected: _achFilter == 0,
              onSelected: (_) => setState(() => _achFilter = 0),
            ),
            ChoiceChip(
              label: Text('جاهز للاستلام ✨ (${claimableList.length})'),
              selected: _achFilter == 1,
              onSelected: (_) => setState(() => _achFilter = 1),
            ),
            ChoiceChip(
              label: Text('مكتمل 💎 (${achievements.where((a) => a.allCompleted).length})'),
              selected: _achFilter == 2,
              onSelected: (_) => setState(() => _achFilter = 2),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                _achFilter == 1
                    ? 'لا توجد مكافآت غير مستلمة حالياً — واصل التركيز لفتح الشارة التالية!'
                    : 'واصل التقدّم لإكمال أول إنجاز ماسي 💎',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ...filtered.map((ach) {
          final accent = Color(ach.colorValue);
          final tier = ach.displayTier;
          final claimIdx = ach.nextClaimableTierIndex;
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: claimIdx != null ? _duoGold : cs.outlineVariant,
                width: claimIdx != null ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (ach.isBigYahuTrack)
                      Container(
                        key: _bigYahuBadgeKey,
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: ach.allCompleted
                                ? const [Color(0xFF0038B8), Color(0xFF1D4ED8)]
                                : [
                                    const Color(0xFF0038B8).withOpacity(0.22),
                                    const Color(0xFF0F172A).withOpacity(0.15),
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: ach.allCompleted
                                ? const Color(0xFF93C5FD)
                                : const Color(0xFF0038B8).withOpacity(0.45),
                            width: 1.8,
                          ),
                        ),
                        child: Opacity(
                          opacity: ach.allCompleted ? 1.0 : 0.45,
                          child: const SaatyLottie(
                            assetName: 'mascot_big_yahu.json',
                            size: 54,
                            moodOverride: SaatyMood.bigYahu,
                          ),
                        ),
                      )
                    else
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Center(
                          child: Text(ach.emoji, style: const TextStyle(fontSize: 26)),
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ach.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              Text(
                                '${tier.rankEmoji} ${tier.displayLabel}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                  color: accent,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ach.description,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // 4 Tier Stars Row
                Row(
                  children: [
                    for (int i = 0; i < ach.tiers.length; i++) ...[
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            color: i < ach.unlockedCount
                                ? accent.withOpacity(0.16)
                                : cs.surfaceContainerHighest.withOpacity(0.5),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: i < ach.unlockedCount
                                  ? accent.withOpacity(0.5)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  ach.tiers[i].customTitle != null
                                      ? '${ach.tiers[i].rankEmoji} ${ach.tiers[i].customTitle}'
                                      : '${ach.tiers[i].rankEmoji} ${ach.tiers[i].target}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: ach.tiers[i].customTitle != null ? 9.2 : 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: i < ach.unlockedCount
                                        ? accent
                                        : cs.onSurfaceVariant,
                                  ),
                                ),
                                if (ach.tiers[i].customTitle != null)
                                  Text(
                                    '${(ach.tiers[i].target / 60).round()} س',
                                    style: TextStyle(
                                      fontSize: 8.8,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (i < ach.tiers.length - 1) const SizedBox(width: 6),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: ach.displayProgress,
                              minHeight: 8,
                              backgroundColor: cs.surfaceContainerHighest,
                              valueColor: AlwaysStoppedAnimation<Color>(accent),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${ach.currentValue} / ${tier.target} ${ach.unitLabel} • المكافأة: +${tier.xpReward} XP',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ),
                    if (claimIdx != null) ...[
                      const SizedBox(width: 10),
                      TactileButton(
                        label: 'استلام +${ach.tiers[claimIdx].xpReward} ⚡',
                        color: _duoGreen,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        borderRadius: 12,
                        onPressed: () => _claimAchievementTier(ach, claimIdx),
                      ),
                    ] else if (ach.allCompleted) ...[
                      const SizedBox(width: 10),
                      const Chip(
                        label: Text('مكتمل 💎', style: TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                    if (ach.isBigYahuTrack) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'معاينة أنيميشن Big yahu',
                        onPressed: () {
                          Offset? targetCenter;
                          final box = _bigYahuBadgeKey.currentContext?.findRenderObject() as RenderBox?;
                          if (box != null) {
                            targetCenter = box.localToGlobal(box.size.center(Offset.zero));
                          }
                          BigYahuCutsceneOverlay.show(
                            context,
                            badgeTargetGlobalCenter: targetCenter,
                            isPreview: true,
                          );
                        },
                        icon: const Icon(Icons.play_circle_fill_rounded, color: Color(0xFF0038B8)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
