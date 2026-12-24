import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/streak_service.dart';
import '../../services/haptic_service.dart';
import 'streaks_palette.dart';
import '../../widgets/saaty_cutscene_overlay.dart';

class WindingMilestoneTrack extends StatelessWidget {
  final StreakSummary summary;
  final int totalLoggedHours;
  final AppSettings settings;
  final Set<int> claimedChests;
  final Future<void> Function(int index) onClaimChest;
  final ValueChanged<int> onClaimChestXp;

  const WindingMilestoneTrack({
    super.key,
    required this.summary,
    required this.totalLoggedHours,
    required this.settings,
    required this.claimedChests,
    required this.onClaimChest,
    required this.onClaimChestXp,
  });

  @override
  Widget build(BuildContext context) {
    final milestones = [
      {
        'title': 'البداية القوية',
        'req': 1,
        'unit': 'يوم',
        'isChest': false,
        'val': summary.currentStreak,
      },
      {
        'title': 'سلسلة 3 أيام',
        'req': 3,
        'unit': 'أيام',
        'isChest': false,
        'val': summary.currentStreak,
      },
      {
        'title': 'صندوق مكافأة +50 XP',
        'req': 3,
        'unit': 'ساعات',
        'isChest': true,
        'val': totalLoggedHours,
      },
      {
        'title': 'أسبوع التزام كامل',
        'req': 7,
        'unit': 'أيام',
        'isChest': false,
        'val': summary.longestStreak,
      },
      {
        'title': 'بطل الـ 15 ساعة',
        'req': 15,
        'unit': 'ساعة',
        'isChest': false,
        'val': totalLoggedHours,
      },
      {
        'title': 'صندوق الأسطورة +100 XP',
        'req': 30,
        'unit': 'ساعة',
        'isChest': true,
        'val': totalLoggedHours,
      },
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
        final claimed = claimedChests.contains(i);

        final bgColor = unlocked
            ? (isChest ? StreaksPalette.duoGold : StreaksPalette.duoGreen)
            : isActive
            ? StreaksPalette.duoOrange
            : Colors.grey.shade400;
        final borderBottomColor = unlocked
            ? (isChest ? const Color(0xFFD97706) : StreaksPalette.duoGreenDark)
            : isActive
            ? StreaksPalette.duoOrangeDark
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: StreaksPalette.duoOrange,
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
                      onClaimChest(i);
                      final reward = i == 2 ? 50 : 100;
                      onClaimChestXp(reward);
                      SaatyCutsceneOverlay.showTreasureChest(
                        context,
                        xpEarned: reward,
                        accessoryKey: settings.mascotAccessory,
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
                                color: StreaksPalette.duoOrange.withOpacity(
                                  0.45,
                                ),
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
