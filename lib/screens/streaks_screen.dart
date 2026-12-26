import 'package:flutter/material.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import '../widgets/desktop/desktop_grid.dart';
import 'streaks/league_progression_section.dart';
import 'streaks/quests_section.dart';
import 'streaks/streak_hero_banner.dart';
import 'streaks/achievements_section.dart';
import 'streaks/streaks_palette.dart';
import 'streaks/weekly_streak_track.dart';
import 'streaks/winding_milestone_track.dart';
import '../models/app_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/haptic_service.dart';
import '../services/social_league_service.dart';
import '../services/daily_quest_service.dart';
import '../services/achievement_service.dart';
import '../services/streak_service.dart';
import '../widgets/saaty_cutscene_overlay.dart';
import 'streaks/habits_section.dart';
import '../widgets/big_yahu_cutscene.dart';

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

  /// The habit tracker's data and actions (#103). Empty when the module is off
  /// or nothing is stored, so the screen still builds on a fresh install.
  final List<HabitWeek> habitWeeks;
  final List<Habit> archivedHabits;
  final void Function({
    Habit? existing,
    String? name,
    String? emoji,
    int? targetPerWeek,
  })? onSaveHabit;
  final ValueChanged<Habit>? onToggleHabitToday;
  final ValueChanged<Habit>? onArchiveHabit;
  final ValueChanged<Habit>? onDeleteHabit;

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
    this.habitWeeks = const [],
    this.archivedHabits = const [],
    this.onSaveHabit,
    this.onToggleHabitToday,
    this.onArchiveHabit,
    this.onDeleteHabit,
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
  final Set<String> _claimingTierKeys = {};
  Set<String> _claimedAchievementKeys = {};
  int _achFilter = 0; // 0: الكل | 1: جاهز للاستلام | 2: مكتمل
  final GlobalKey _bigYahuBadgeKey = GlobalKey();
  List<LeaderboardPlayer>? _livePlayers;
  bool _loadingLeague = false;
  bool _questClaimed = false;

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
    final claimKey = '${ach.id}:$tierIndex';
    if (_claimingTierKeys.contains(claimKey) ||
        _claimedAchievementKeys.contains(claimKey)) {
      return;
    }
    _claimingTierKeys.add(claimKey);
    try {
      final tier = ach.tiers[tierIndex];
      HapticService.success();
      final updated =
          await AchievementService.markTierClaimed(ach.id, tierIndex);
      if (mounted) {
        setState(() => _claimedAchievementKeys = updated);
      }
      widget.onClaimChestXp(tier.xpReward);
      if (mounted) {
        if (tier.isMythicBigYahu) {
          Offset? targetCenter;
          final box = _bigYahuBadgeKey.currentContext?.findRenderObject()
              as RenderBox?;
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
    } finally {
      _claimingTierKeys.remove(claimKey);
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
    if (oldWidget.settings.syncUserId != widget.settings.syncUserId) {
      _claimedChests.clear();
      _claimedAchievementKeys.clear();
      _questClaimed = false;
      _loadClaimedRewards();
      _loadClaimedAchievements();
    }
    if (_subTab == 3 && !widget.settings.habitsEnabled) {
      _subTab = 0;
    }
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

    final desktop = SaatyPaletteScope.maybeMetricsOf(context);
    if (desktop != null) {
      return _buildDesktop(
        context,
        achievements: achievements,
        claimableAchCount: claimableAchCount,
        players: players,
      );
    }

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
        _subTabSwitcher(claimableAchCount),
        const SizedBox(height: 16),

        if (_subTab == 0) ...[
          StreakHeroBanner(
            summary: widget.summary,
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
            onClaimFriendQuest: () async {
              setState(() => _questClaimed = true);
              await _persistFriendQuestClaimed();
            },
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
            onClaimTier: _claimAchievementTier,
            badgeKey: _bigYahuBadgeKey,
            settings: widget.settings,
          ),
        ] else if (_subTab == 3) ...[
          _habitsSection(),
        ] else ...[
          // Duolingo Weekly League Leaderboard
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: SaatyPaletteScope.paletteOf(context).card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: SaatyPaletteScope.paletteOf(context).border,
                width: SaatyShape.hairline,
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
                        style: TextStyle(
                          color: SaatyPaletteScope.paletteOf(context).inkPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'أعلى 3 متسابقين يصعدون للدوري التالي هذا الأسبوع!',
                        style: TextStyle(
                          color: SaatyPaletteScope.paletteOf(context).inkSecondary,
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
          ...List.generate(
            players.length,
            (idx) => _leagueRow(context, players[idx], idx + 1),
          ),
        ],
      ],
    );
  }
  /// The desktop streaks screen. The shell hosts it, so the three sub-tabs are
  /// a segmented control on the title line rather than a second header, and
  /// each tab lays its sections out on the same twelve-column grid as Home and
  /// الإحصائيات: the hero and the league beside it, the weekly track beside the
  /// shared quest, the milestone path beside the friend quest. Every card keeps
  /// its own height instead of being stretched into a band.
  Widget _buildDesktop(
    BuildContext context, {
    required List<AchievementProgress> achievements,
    required int claimableAchCount,
    required List<LeaderboardPlayer> players,
  }) {
    final palette = SaatyPaletteScope.paletteOf(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopScreenHeader(
            title: 'السلسلة',
            subtitle:
                '${widget.summary.currentStreak} يوم متتالي • ${widget.summary.totalXp} XP',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.onOpenShop != null) ...[
                  OutlinedButton.icon(
                    onPressed: widget.onOpenShop,
                    icon: const Icon(Icons.storefront_rounded, size: 18),
                    label: const Text('متجر الـ XP'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (widget.onOpenFocusRooms != null) ...[
                  OutlinedButton.icon(
                    onPressed: widget.onOpenFocusRooms,
                    icon: const Icon(Icons.groups_rounded, size: 18),
                    label: const Text('غرف التركيز'),
                  ),
                  const SizedBox(width: 16),
                ],
                _subTabSwitcher(claimableAchCount),
              ],
            ),
          ),
          const SizedBox(height: SaatyMetrics.gridGutter),
          if (_subTab == 0) ...[
            DesktopGridRow(
              cells: [
                DesktopCell(
                  7,
                  StreakHeroBanner(
                    summary: widget.summary,
                    flameAnimation: _flameCtrl,
                    settings: widget.settings,
                    canRepairStreak: widget.canRepairStreak,
                    onRepairStreak: widget.onRepairStreak,
                  ),
                ),
                DesktopCell(
                  5,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LeagueProgressionSection(summary: widget.summary),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: SaatyMetrics.gridGutter),
            DesktopGridRow(
              cells: [
                DesktopCell(5, WeeklyStreakTrack(summary: widget.summary)),
                DesktopCell(
                  7,
                  DailyQuestsSection(
                    dailyQuests: widget.dailyQuests,
                    onClaimDailyQuest: widget.onClaimDailyQuest,
                  ),
                ),
              ],
            ),
            const SizedBox(height: SaatyMetrics.gridGutter),
            DesktopGridRow(
              cells: [
                DesktopCell(
                  7,
                  WindingMilestoneTrack(
                    summary: widget.summary,
                    totalLoggedHours: widget.totalLoggedHours,
                    settings: widget.settings,
                    claimedChests: _claimedChests,
                    onClaimChest: _claimChest,
                    onClaimChestXp: widget.onClaimChestXp,
                  ),
                ),
                DesktopCell(
                  5,
                  FriendQuestCard(
                    settings: widget.settings,
                    totalLoggedHours: widget.totalLoggedHours,
                    friendQuestClaimed: _questClaimed,
                    onClaimFriendQuest: () async {
                      setState(() => _questClaimed = true);
                      await _persistFriendQuestClaimed();
                    },
                    onClaimChestXp: widget.onClaimChestXp,
                  ),
                ),
              ],
            ),
          ] else if (_subTab == 2) ...[
            AchievementsSection(
              achievements: achievements,
              filter: _achFilter,
              onFilterChanged: (v) => setState(() => _achFilter = v),
              onClaimTier: _claimAchievementTier,
              badgeKey: _bigYahuBadgeKey,
              settings: widget.settings,
            ),
          ] else if (_subTab == 3) ...[
            _habitsSection(),
          ] else ...[
            DesktopGridRow(
              cells: [
                DesktopCell(5, _leagueSummaryCard(context, palette)),
                DesktopCell(
                  7,
                  DesktopCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'ترتيب الأسبوع',
                          style:
                              SaatyType.headingStyle(palette.inkPrimary, size: 15),
                        ),
                        const SizedBox(height: 8),
                        if (_loadingLeague)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else
                          for (var i = 0; i < players.length; i++)
                            _leagueRow(context, players[i], i + 1),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The habit tracker sub-tab, shared by the phone list and the desktop grid.
  Widget _habitsSection() {
    return HabitsSection(
      weeks: widget.habitWeeks,
      archived: widget.archivedHabits,
      onToggleToday: (habit) {
        HapticService.tap();
        widget.onToggleHabitToday?.call(habit);
      },
      onCreate: () => _openHabitDialog(),
      onEdit: (habit) => _openHabitDialog(existing: habit),
      onArchive: (habit) {
        HapticService.tap();
        widget.onArchiveHabit?.call(habit);
      },
      onDelete: (habit) => _confirmDeleteHabit(habit),
    );
  }

  /// Creates or edits a habit: a name, an optional emoji and a weekly target
  /// of 1..7 days.
  Future<void> _openHabitDialog({Habit? existing}) async {
    final result = await showDialog<({String name, String? emoji, int target})>(
      context: context,
      builder: (_) => _HabitEditorDialog(existing: existing),
    );
    if (result == null) return;
    widget.onSaveHabit?.call(
      existing: existing,
      name: result.name,
      emoji: result.emoji,
      targetPerWeek: result.target,
    );
  }

  Future<void> _confirmDeleteHabit(Habit habit) async {
    HapticService.tap();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف العادة'),
        content: Text('هتحذف «${habit.name}» وكل أيامها المسجّلة؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok == true) widget.onDeleteHabit?.call(habit);
  }

  Widget _subTabSwitcher(int claimableAchCount) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 520;
        Widget segLabel(String text) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, maxLines: 1, softWrap: false),
        );
        return SegmentedButton<int>(
          showSelectedIcon: false,
          style: compact
              ? SegmentedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  visualDensity: VisualDensity.compact,
                )
              : null,
          segments: [
            ButtonSegment(
              value: 0,
              icon: compact
                  ? null
                  : const Icon(Icons.local_fire_department_rounded),
              label: segLabel('السلسلة'),
            ),
            ButtonSegment(
              value: 2,
              icon: compact ? null : const Icon(Icons.military_tech_rounded),
              label: segLabel(
                claimableAchCount > 0
                    ? 'الإنجازات ($claimableAchCount)'
                    : 'الإنجازات',
              ),
            ),
            ButtonSegment(
              value: 1,
              icon: compact ? null : const Icon(Icons.emoji_events_rounded),
              label: segLabel('الدوري'),
            ),
            if (widget.settings.habitsEnabled)
              ButtonSegment(
                value: 3,
                icon: compact ? null : const Icon(Icons.repeat_rounded),
                label: segLabel('العادات'),
              ),
          ],
          selected: {
            (_subTab == 3 && !widget.settings.habitsEnabled) ? 0 : _subTab,
          },
          onSelectionChanged: (s) {
            HapticService.select();
            setState(() => _subTab = s.first);
            if (s.first == 1) {
              _loadLiveLeague();
              widget.onLeagueOpened?.call();
            }
          },
        );
      },
    );
  }

  /// The league you are in, as a shell card rather than the gradient banner the
  /// mobile tab uses: on the desktop the header line is the only band.
  Widget _leagueSummaryCard(BuildContext context, SaatyPalette palette) {
    return DesktopCard(
      accent: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                widget.summary.leagueEmoji,
                style: const TextStyle(fontSize: 32),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.summary.leagueName,
                      style: SaatyType.headingStyle(palette.inkPrimary, size: 18),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'أعلى 3 متسابقين يصعدون للدوري التالي هذا الأسبوع!',
                      style: SaatyType.bodyStyle(palette.inkSecondary, size: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton.icon(
                onPressed: _loadingLeague ? null : _loadLiveLeague,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(
                  _loadingLeague ? 'جاري التحديث...' : 'تحديث الدوري الحي',
                ),
              ),
            ],
          ),
          if (widget.settings.supabaseUrl.trim().isEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'سجّل الدخول من الإعدادات عشان تنضم للدوري الجماعي. حالياً يظهر حسابك فقط.',
              style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
            ),
          ],
        ],
      ),
    );
  }

  /// One rank of the leaderboard, shared by the mobile list and the desktop
  /// card so a player reads the same in both.
  Widget _leagueRow(BuildContext context, LeaderboardPlayer p, int rank) {
    final cs = Theme.of(context).colorScheme;
    final isPromotion = rank <= 3;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: p.isCurrentUser
            ? StreaksPalette.duoGreen.withValues(alpha: 0.14)
            : cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: p.isCurrentUser ? StreaksPalette.duoGreen : cs.outlineVariant,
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
                color: isPromotion
                    ? StreaksPalette.duoGreen
                    : cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 10),
          CircleAvatar(
            radius: 20,
            backgroundColor: cs.surfaceContainerHighest,
            child: Text(p.avatarEmoji, style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.isCurrentUser
                      ? (p.name.trim() == 'أنت' ? 'أنت' : '${p.name} (أنت)')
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
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: StreaksPalette.duoGold.withValues(alpha: 0.2),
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
  }
}

class _HabitEditorDialog extends StatefulWidget {
  const _HabitEditorDialog({this.existing});

  final Habit? existing;

  @override
  State<_HabitEditorDialog> createState() => _HabitEditorDialogState();
}

class _HabitEditorDialogState extends State<_HabitEditorDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emojiCtrl;
  late int _target;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _emojiCtrl = TextEditingController(text: widget.existing?.emoji ?? '');
    _target = widget.existing?.targetPerWeek ?? 7;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emojiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'عادة جديدة' : 'تعديل العادة'),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'اسم العادة',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _emojiCtrl,
              decoration: const InputDecoration(
                labelText: 'إيموجي (اختياري)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'الهدف الأسبوعي: $_target من 7 أيام',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var d = 1; d <= 7; d++)
                  ChoiceChip(
                    label: Text('$d'),
                    selected: _target == d,
                    onSelected: (_) => setState(() => _target = d),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            final emoji = _emojiCtrl.text.trim();
            Navigator.of(context).pop((
              name: _nameCtrl.text.trim(),
              emoji: emoji.isEmpty ? null : emoji,
              target: _target,
            ));
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
