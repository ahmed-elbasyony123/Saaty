import 'package:flutter/material.dart';

import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';
import '../../models/app_models.dart';
import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';
import '../../widgets/desktop/desktop_grid.dart';
import 'streaks_palette.dart';
import '../../services/achievement_service.dart';
import '../../widgets/saaty_lottie.dart';
import '../../widgets/tactile_button.dart';
import '../../widgets/big_yahu_cutscene.dart';

class AchievementsSection extends StatelessWidget {
  final List<AchievementProgress> achievements;
  final int filter;
  final ValueChanged<int> onFilterChanged;
  final Set<String> claimedKeys;
  final Future<void> Function(AchievementProgress ach, int tierIndex)
  onClaimTier;
  final GlobalKey badgeKey;
  final AppSettings settings;

  const AchievementsSection({
    super.key,
    required this.achievements,
    required this.filter,
    required this.onFilterChanged,
    required this.claimedKeys,
    required this.onClaimTier,
    required this.badgeKey,
    required this.settings,
  });

  /// Unlocked tiers plus the immediate next one. Nothing past that is drawn,
  /// so a player never sees how far a track goes before reaching it.
  int _visibleTierCount(AchievementProgress ach) {
    if (ach.allCompleted) return ach.tiers.length;
    return (ach.unlockedCount + 1).clamp(1, ach.tiers.length);
  }

  /// One tier slot. An unlocked slot keeps its rank and target; a locked slot
  /// is dimmed under a dark translucent mask with a "?" so its name stays a
  /// surprise until it is unlocked.
  Widget _tierSlot(
    BuildContext context,
    AchievementProgress ach,
    int index,
    Color accent,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tier = ach.tiers[index];
    final unlocked = index < ach.unlockedCount;
    final content = Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: unlocked
            ? accent.withOpacity(0.16)
            : cs.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: unlocked ? accent.withOpacity(0.5) : Colors.transparent,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tier.customTitle != null
                  ? '${tier.rankEmoji} ${tier.customTitle}'
                  : '${tier.rankEmoji} ${tier.target}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: tier.customTitle != null ? 9.2 : 10.5,
                fontWeight: FontWeight.bold,
                color: unlocked ? accent : cs.onSurfaceVariant,
              ),
            ),
            if (tier.customTitle != null)
              Text(
                '${(tier.target / 60).round()} س',
                style: TextStyle(fontSize: 8.8, color: cs.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
    if (unlocked) return content;
    return Stack(
      children: [
        Opacity(opacity: 0.22, child: content),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.55),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child: Icon(Icons.help_rounded, size: 14, color: Colors.white70),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tierTrack(
    BuildContext context,
    AchievementProgress ach,
    Color accent,
  ) {
    final visible = _visibleTierCount(ach);
    // Chips, not bands: an Expanded slot stretched a single locked tier across
    // the whole card, which read as a broken progress bar with a dot in it.
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (int i = 0; i < visible; i++)
          SizedBox(width: 96, child: _tierSlot(context, ach, i, accent)),
      ],
    );
  }



  /// The desktop achievements tab: the counts and the filter on one line, then
  /// the tracks two to a grid row. The gradient banner stays a mobile-only
  /// treatment, so the desktop header is the shell's own card and type.
  Widget _buildDesktop(
    BuildContext context, {
    required List<AchievementProgress> filtered,
    required List<AchievementProgress> claimableList,
    required int totalTiers,
    required int unlockedTiers,
  }) {
    final palette = SaatyPaletteScope.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'لوحة الإنجازات',
              style: SaatyType.headingStyle(palette.inkPrimary, size: 16),
            ),
            const SizedBox(width: 10),
            Text(
              'فتحت $unlockedTiers من أصل $totalTiers شارة • ${claimableList.length} مكافأة جاهزة للاستلام',
              style: SaatyType.bodyStyle(palette.inkTertiary, size: 12),
            ),
            const Spacer(),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: Text('الكل (${achievements.length})'),
                  selected: filter == 0,
                  onSelected: (_) => onFilterChanged(0),
                ),
                ChoiceChip(
                  label: Text('جاهز للاستلام ✨ (${claimableList.length})'),
                  selected: filter == 1,
                  onSelected: (_) => onFilterChanged(1),
                ),
                ChoiceChip(
                  label: Text(
                    'مكتمل 💎 (${achievements.where((a) => a.allCompleted).length})',
                  ),
                  selected: filter == 2,
                  onSelected: (_) => onFilterChanged(2),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: SaatyMetrics.gridGutter),
        if (filtered.isEmpty)
          DesktopCard(
            child: Text(
              filter == 1
                  ? 'لا توجد مكافآت غير مستلمة حالياً — واصل التركيز لفتح الشارة التالية!'
                  : 'واصل التقدّم لإكمال أول إنجاز ماسي 💎',
              style: SaatyType.bodyStyle(palette.inkSecondary),
            ),
          )
        else
          DesktopGridFlow(
            span: 6,
            children: [
              for (final ach in filtered) _achievementCard(context, ach),
            ],
          ),
      ],
    );
  }

  /// One achievement track, shared by the mobile list and the desktop grid so
  /// the card, its spoiler mask and its claim button are the same in both.
  Widget _achievementCard(BuildContext context, AchievementProgress ach) {
    final cs = Theme.of(context).colorScheme;
    final accent = Color(ach.colorValue);
    final tier = ach.displayTier;
    final displayLocked = ach.displayTierIndex >= ach.unlockedCount;
    final claimIdx = ach.nextClaimableTierIndex;
    return Container(
  margin: const EdgeInsets.only(bottom: 12),
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: cs.surface,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(
      color: claimIdx != null
          ? StreaksPalette.duoGold
          : cs.outlineVariant,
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
              key: badgeKey,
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
                child: Text(
                  ach.emoji,
                  style: const TextStyle(fontSize: 26),
                ),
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
                      displayLocked
                          ? '❓ شارة مقفلة'
                          : '${tier.rankEmoji} ${tier.displayLabel}',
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
                  // The focus track's blurb spells out every tier
                  // name, so it stays hidden until the track is done.
                  ach.isBigYahuTrack && !ach.allCompleted
                      ? 'واصل التركيز لفتح الشارة التالية — التفاصيل تظهر بعد فتحها 🔒'
                      : ach.description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      // Spoiler-free tier track: unlocked tiers, then the single
      // next tier behind a "?" mask.
      _tierTrack(context, ach, accent),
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
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          if (claimIdx != null) ...[
            const SizedBox(width: 10),
            TactileButton(
              label: 'استلام +${ach.tiers[claimIdx].xpReward} ⚡',
              color: StreaksPalette.duoGreen,
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              borderRadius: 12,
              onPressed: () => onClaimTier(ach, claimIdx),
            ),
          ] else if (ach.allCompleted) ...[
            const SizedBox(width: 10),
            const Chip(
              label: Text('مكتمل 💎', style: TextStyle(fontSize: 11)),
              visualDensity: VisualDensity.compact,
            ),
          ],
          // Preview only after the first tier is unlocked; before
          // that the cutscene would spoil the reward.
          if (ach.isBigYahuTrack && ach.unlockedCount > 0) ...[
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'معاينة أنيميشن Big yahu',
              onPressed: () {
                Offset? targetCenter;
                final box =
                    badgeKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box != null) {
                  targetCenter = box.localToGlobal(
                    box.size.center(Offset.zero),
                  );
                }
                BigYahuCutsceneOverlay.show(
                  context,
                  badgeTargetGlobalCenter: targetCenter,
                  isPreview: true,
                );
              },
              icon: const Icon(
                Icons.play_circle_fill_rounded,
                color: Color(0xFF0038B8),
              ),
            ),
          ],
        ],
      ),
    ],
  ),
);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final totalTiers = achievements.fold<int>(0, (s, a) => s + a.tiers.length);
    final unlockedTiers = achievements.fold<int>(
      0,
      (s, a) => s + a.unlockedCount,
    );
    final claimableList = achievements.where((a) => a.hasClaimable).toList();
    final filtered = switch (filter) {
      1 => claimableList,
      2 => achievements.where((a) => a.allCompleted).toList(),
      _ => achievements,
    };
    final desktop = SaatyPaletteScope.maybeMetricsOf(context);
    if (desktop != null) {
      return _buildDesktop(
        context,
        filtered: filtered,
        claimableList: claimableList,
        totalTiers: totalTiers,
        unlockedTiers: unlockedTiers,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              SaatyLottie(
                assetName: 'mascot_proud.json',
                size: 74,
                accessoryKey: settings.mascotAccessory,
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
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFFFFC800),
                        ),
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
              selected: filter == 0,
              onSelected: (_) => onFilterChanged(0),
            ),
            ChoiceChip(
              label: Text('جاهز للاستلام ✨ (${claimableList.length})'),
              selected: filter == 1,
              onSelected: (_) => onFilterChanged(1),
            ),
            ChoiceChip(
              label: Text(
                'مكتمل 💎 (${achievements.where((a) => a.allCompleted).length})',
              ),
              selected: filter == 2,
              onSelected: (_) => onFilterChanged(2),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                filter == 1
                    ? 'لا توجد مكافآت غير مستلمة حالياً — واصل التركيز لفتح الشارة التالية!'
                    : 'واصل التقدّم لإكمال أول إنجاز ماسي 💎',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ...filtered.map((ach) {
          return _achievementCard(context, ach);
        }),
      ],
    );
  }
}
