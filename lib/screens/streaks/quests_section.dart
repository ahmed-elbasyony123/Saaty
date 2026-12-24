import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/streak_service.dart';
import '../../services/haptic_service.dart';
import 'streaks_palette.dart';
import '../../services/daily_quest_service.dart';
import '../../platform/platform.dart';
import '../../widgets/saaty_cutscene_overlay.dart';

class DailyQuestsSection extends StatelessWidget {
  final List<DailyQuest> dailyQuests;
  final ValueChanged<DailyQuest>? onClaimDailyQuest;

  const DailyQuestsSection({
    super.key,
    required this.dailyQuests,
    required this.onClaimDailyQuest,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dailyQuests.isNotEmpty) ...[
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
                        color: StreaksPalette.duoGold.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${dailyQuests.where((q) => q.completed).length}/${dailyQuests.length} مكتمل',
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
                ...dailyQuests.map((q) {
                  final done = q.completed;
                  final claimed = q.claimed;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: claimed
                          ? StreaksPalette.duoGreen.withOpacity(0.08)
                          : cs.surfaceContainerHighest.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: done && !claimed
                            ? StreaksPalette.duoGold
                            : (claimed
                                  ? StreaksPalette.duoGreen.withOpacity(0.45)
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
                                  color: StreaksPalette.duoGreen.withOpacity(
                                    0.16,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'تم الاستلام ✓',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: StreaksPalette.duoGreenDark,
                                  ),
                                ),
                              )
                            else if (done)
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: StreaksPalette.duoGold,
                                  foregroundColor: Colors.black87,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: onClaimDailyQuest == null
                                    ? null
                                    : () => onClaimDailyQuest!(q),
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
                                  color: done
                                      ? StreaksPalette.duoGreen
                                      : StreaksPalette.duoBlue,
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

        // 7-Day Weekly Streak Track,
      ],
    );
  }
}

class FriendQuestCard extends StatelessWidget {
  final AppSettings settings;
  final int totalLoggedHours;
  final bool friendQuestClaimed;
  final Future<void> Function() onClaimFriendQuest;
  final ValueChanged<int> onClaimChestXp;

  const FriendQuestCard({
    super.key,
    required this.settings,
    required this.totalLoggedHours,
    required this.friendQuestClaimed,
    required this.onClaimFriendQuest,
    required this.onClaimChestXp,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // v5.0 Friend Quest Card (Shared Weekly Challenge)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: StreaksPalette.duoGreen.withOpacity(0.6),
              width: 1.8,
            ),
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
                      settings.friendQuestPartner.trim().isEmpty
                          ? 'تحدي الأصدقاء'
                          : 'تحدي الأصدقاء مع ${settings.friendQuestPartner}',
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
                      AppDependencies.current.files.shareText(
                        'انضم معي لتحدي الأسبوع في تطبيق ساعتي! كود التحدي: ${settings.friendQuestCode}',
                      );
                    },
                    icon: const Icon(Icons.share_outlined, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'الهدف المشترك: ${settings.friendQuestTargetHours} ساعة تركيز هذا الأسبوع (أنت: ${totalLoggedHours} س)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: (totalLoggedHours / settings.friendQuestTargetHours)
                    .clamp(0.0, 1.0),
                minHeight: 10,
                borderRadius: BorderRadius.circular(10),
                color: StreaksPalette.duoGreen,
              ),
              const SizedBox(height: 10),
              if (totalLoggedHours >= settings.friendQuestTargetHours &&
                  !friendQuestClaimed)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      HapticService.success();

                      onClaimFriendQuest();
                      onClaimChestXp(150);
                      SaatyCutsceneOverlay.showTreasureChest(
                        context,
                        xpEarned: 150,
                        accessoryKey: settings.mascotAccessory,
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: StreaksPalette.duoGreen,
                    ),
                    child: const Text('استلم مكافأة تحدي الأصدقاء +150 XP 🎁'),
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // Duolingo Winding Zigzag Milestone Track!,
      ],
    );
  }
}
