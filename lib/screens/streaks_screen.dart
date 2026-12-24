import 'package:flutter/material.dart';
import 'streaks/league_progression_section.dart';
import 'streaks/quests_section.dart';
import 'streaks/streak_hero_banner.dart';
import 'streaks/achievements_section.dart';
import 'streaks/weekly_streak_track.dart';
import 'streaks/winding_milestone_track.dart';
import 'package:flutter/services.dart';
import '../models/app_models.dart';
import '../widgets/saaty_lottie.dart';
import '../widgets/tactile_button.dart';
import '../platform/platform.dart';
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

  Future<void> _claimAchievementTier(
    AchievementProgress ach,
    int tierIndex,
  ) async {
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
        final box =
            _bigYahuBadgeKey.currentContext?.findRenderObject() as RenderBox?;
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

  /// Marks a chest claimed in the UI and persists it.
  Future<void> _claimChest(int idx) async {
    setState(() => _claimedChests.add(idx));
    await _persistClaimedChest(idx);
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
    final players =
        _livePlayers ??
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
                claimableAchCount > 0
                    ? 'الإنجازات ($claimableAchCount)'
                    : 'الإنجازات',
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
          StreakHeroBanner(
            summary: widget.summary,
            totalLoggedHours: widget.totalLoggedHours,
            flameAnimation: _flameCtrl,
            settings: widget.settings,
            canRepairStreak: widget.canRepairStreak,
            onRepairStreak: widget.onRepairStreak,
          ),
          LeagueProgressionSection(summary: widget.summary),
          DailyQuestsSection(
            dailyQuests: widget.dailyQuests,
            onClaimDailyQuest: widget.onClaimDailyQuest,
          ),
          WeeklyStreakTrack(summary: widget.summary),

          FriendQuestCard(
            settings: widget.settings,
            totalLoggedHours: widget.totalLoggedHours,
            friendQuestClaimed: _questClaimed,
            onClaimFriendQuest: _persistFriendQuestClaimed,
            onClaimChestXp: widget.onClaimChestXp,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'مسار الإنجازات',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
            ),
          ),
          const SizedBox(height: 12),
          WindingMilestoneTrack(
            summary: widget.summary,
            totalLoggedHours: widget.totalLoggedHours,
            settings: widget.settings,
            claimedChests: _claimedChests,
            onClaimChest: _claimChest,
            onClaimChestXp: widget.onClaimChestXp,
          ),
        ] else if (_subTab == 2) ...[
          AchievementsSection(
            achievements: achievements,
            filter: _achFilter,
            onFilterChanged: (v) => setState(() => _achFilter = v),
            claimedKeys: _claimedAchievementKeys,
            onClaimTier: _claimAchievementTier,
            badgeKey: _bigYahuBadgeKey,
            settings: widget.settings,
          ),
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
              label: Text(
                _loadingLeague ? 'جاري التحديث...' : 'تحديث الدوري الحي',
              ),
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
                    child: Text(
                      p.avatarEmoji,
                      style: const TextStyle(fontSize: 20),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.isCurrentUser
                              ? (p.name.trim() == 'أنت'
                                    ? 'أنت'
                                    : '${p.name} (أنت)')
                              : p.name,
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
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
}
