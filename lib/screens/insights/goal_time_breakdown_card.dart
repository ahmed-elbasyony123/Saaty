import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import 'insights_formatters.dart';

class GoalTimeBreakdownCard extends StatelessWidget {
  final List<Goal> goals;

  const GoalTimeBreakdownCard({super.key, required this.goals});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final goalsWithTime =
        goals
            .where(
              (g) =>
                  g.totalLoggedMinutes > 0 ||
                  g.milestones.any((m) => m.spentMinutes > 0),
            )
            .toList()
          ..sort(
            (a, b) => b.totalLoggedMinutes.compareTo(a.totalLoggedMinutes),
          );

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '🎯 تحليل وقت الأهداف والخطوات الفرعية',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'إجمالي الوقت المستغرق في كل هدف وتفاصيل خطواته الفرعية',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (goalsWithTime.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'اربط جلسات البومودورو بأهدافك وخطواتك الفرعية لعرض التحليل هنا.',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
              )
            else
              ...goalsWithTime.map((g) {
                final totalMin = g.totalLoggedMinutes;
                final targetMin = g.targetHours * 60;
                final ratio = targetMin > 0
                    ? (totalMin / targetMin).clamp(0.0, 1.0)
                    : 0.0;
                final activeMilestones = g.milestones
                    .where((m) => m.spentMinutes > 0 || m.done)
                    .toList();
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              g.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: cs.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              formatMinutesAsDuration(totalMin),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 7,
                        ),
                      ),
                      if (activeMilestones.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ...activeMilestones.map(
                          (m) => Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Icon(
                                  m.done
                                      ? Icons.check_circle_rounded
                                      : Icons.subdirectory_arrow_left_rounded,
                                  size: 15,
                                  color: m.done
                                      ? const Color(0xFF16A34A)
                                      : cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    m.text,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurface,
                                      decoration: m.done
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                ),
                                Text(
                                  formatMinutesAsDuration(m.spentMinutes),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: cs.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
