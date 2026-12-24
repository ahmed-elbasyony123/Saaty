import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/streak_service.dart';
import '../../services/haptic_service.dart';
import 'streaks_palette.dart';
import '../../widgets/saaty_cutscene_overlay.dart';

class StreakHeroBanner extends StatelessWidget {
  final StreakSummary summary;
  final int totalLoggedHours;
  final Animation<double> flameAnimation;
  final AppSettings settings;
  final bool canRepairStreak;
  final Future<void> Function()? onRepairStreak;

  const StreakHeroBanner({
    super.key,
    required this.summary,
    required this.totalLoggedHours,
    required this.flameAnimation,
    required this.settings,
    required this.canRepairStreak,
    required this.onRepairStreak,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              bottom: BorderSide(color: StreaksPalette.duoOrangeDark, width: 5),
            ),
          ),
          child: Row(
            children: [
              AnimatedBuilder(
                animation: flameAnimation,
                builder: (_, child) {
                  final scale = 0.95 + (flameAnimation.value * 0.12);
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
                      '${summary.currentStreak} أيام متتالية',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'أطول سلسلة: ${summary.longestStreak} أيام • ${summary.totalXp} XP ⚡',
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
                            color: StreaksPalette.duoBlue,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '❄️ ${settings.streakFreezes} تجميد سلسلة',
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
                              currentStreak: summary.currentStreak == 0
                                  ? 14
                                  : summary.currentStreak,
                              accessoryKey: settings.mascotAccessory,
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

        if (canRepairStreak && onRepairStreak != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF59E0B), width: 1.5),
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
                  style: TextStyle(color: Color(0xFF92400E), fontSize: 12),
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
                      await onRepairStreak!();
                      if (context.mounted) {
                        SaatyCutsceneOverlay.showStreakRepair(
                          context,
                          restoredStreakDays: summary.currentStreak + 1,
                          accessoryKey: settings.mascotAccessory,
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

        // Level & 8-League Progression Card,
      ],
    );
  }
}
