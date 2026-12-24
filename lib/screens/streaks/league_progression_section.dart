import 'package:flutter/material.dart';
import '../../services/streak_service.dart';
import 'streaks_palette.dart';

class LeagueProgressionSection extends StatelessWidget {
  final StreakSummary summary;

  const LeagueProgressionSection({super.key, required this.summary});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                      'المستوى ${summary.level}',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Flexible: on the desktop grid this card is a cell, not the
                  // full phone width, so the league name ellipsizes instead of
                  // overflowing the row.
                  Flexible(
                    child: Text(
                      '${summary.leagueEmoji} ${summary.leagueName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (summary.streakMultiplier > 1.0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: StreaksPalette.duoOrange.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '×${summary.streakMultiplier.toStringAsFixed(2)} XP',
                        style: const TextStyle(
                          color: StreaksPalette.duoOrangeDark,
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
                  value: summary.levelProgress,
                  minHeight: 10,
                  backgroundColor: cs.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 6),
              // A Wrap, not a Row: in a grid cell the two figures no longer fit
              // on one line, and they must not overflow the card.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    '${summary.currentLevelXp} / ${summary.nextLevelXpRequired} XP للمستوى التالي',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (summary.nextLeagueName != null)
                    Text(
                      'باقي ${summary.xpToNextLeague} XP لـ ${summary.nextLeagueName}',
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

        // Daily Quests Card,
      ],
    );
  }
}
