import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/app_models.dart';
import '../widgets/saaty_lottie.dart';
import '../widgets/tactile_button.dart';
import 'package:share_plus/share_plus.dart';
import '../services/haptic_service.dart';
import '../services/social_league_service.dart';
import '../services/streak_service.dart';
import '../widgets/streak_celebration_dialog.dart';

class StreaksScreen extends StatefulWidget {
  final StreakSummary summary;
  final AppSettings settings;
  final int totalLoggedHours;
  final ValueChanged<int> onClaimChestXp;
  final bool isActive;
  final VoidCallback? onOpenShop;
  final VoidCallback? onOpenFocusRooms;
  final VoidCallback? onLeagueOpened;

  const StreaksScreen({
    super.key,
    required this.summary,
    required this.settings,
    required this.totalLoggedHours,
    required this.onClaimChestXp,
    this.isActive = true,
    this.onOpenShop,
    this.onOpenFocusRooms,
    this.onLeagueOpened,
  });

  @override
  State<StreaksScreen> createState() => _StreaksScreenState();
}

class _StreaksScreenState extends State<StreaksScreen>
    with SingleTickerProviderStateMixin {
  int _subTab = 0; // 0: المسار والسلسلة | 1: الدوري (Leaderboard)
  late AnimationController _flameCtrl;
  final Set<int> _claimedChests = {};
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
    _loadLiveLeague();
    _flameCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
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
          segments: const [
            ButtonSegment(
              value: 0,
              icon: Icon(Icons.local_fire_department_rounded),
              label: Text('السلسلة'),
            ),
            ButtonSegment(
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
                              showDialog(
                                context: context,
                                builder: (_) => StreakCelebrationDialog(
                                  streakDays: widget.summary.currentStreak == 0
                                      ? 1
                                      : widget.summary.currentStreak,
                                  xpEarned: 15,
                                ),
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
                                '✨ معاينة الاحتفال',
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
          const SizedBox(height: 16),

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
                        widget.onClaimChestXp(150);
                        showDialog(
                          context: context,
                          builder: (_) => StreakCelebrationDialog(
                            streakDays: widget.summary.currentStreak == 0
                                ? 1
                                : widget.summary.currentStreak,
                            xpEarned: 150,
                          ),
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
                      final reward = i == 2 ? 50 : 100;
                      widget.onClaimChestXp(reward);
                      showDialog(
                        context: context,
                        builder: (_) => StreakCelebrationDialog(
                          streakDays: widget.summary.currentStreak == 0
                              ? 1
                              : widget.summary.currentStreak,
                          xpEarned: reward,
                        ),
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
}
