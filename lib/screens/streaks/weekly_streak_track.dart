import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/streak_service.dart';
import '../../services/haptic_service.dart';
import 'streaks_palette.dart';

class WeeklyStreakTrack extends StatelessWidget {
  final StreakSummary summary;

  const WeeklyStreakTrack({super.key, required this.summary});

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
              const Text(
                'مسار الأسبوع الحالي',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(7, (i) {
                  final done = summary.last7DaysCompleted[i];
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
                              ? StreaksPalette.duoOrange
                              : isToday
                              ? StreaksPalette.duoOrange.withOpacity(0.15)
                              : cs.surfaceContainerHighest,
                          border: isToday && !done
                              ? Border.all(
                                  color: StreaksPalette.duoOrange,
                                  width: 2.5,
                                )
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
                        summary.last7DaysLabels[i],
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isToday
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isToday
                              ? StreaksPalette.duoOrange
                              : cs.onSurfaceVariant,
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
      ],
    );
  }
}
