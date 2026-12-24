import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/update_check_service.dart';
import '../../widgets/saaty_lottie.dart';

/// Compact top summary: progress, streak and Saaty state.
class HomeSummaryBanner extends StatelessWidget {
  final AppSettings settings;
  final UpdateInfo? update;
  final VoidCallback onDismissUpdate;
  final String mascotAsset;
  final int loggedSlots;
  final String moodText;
  final Color moodColor;
  final double progress;
  final int totalSlots;

  const HomeSummaryBanner({
    super.key,
    required this.settings,
    required this.update,
    required this.onDismissUpdate,
    required this.mascotAsset,
    required this.loggedSlots,
    required this.moodText,
    required this.moodColor,
    required this.progress,
    required this.totalSlots,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          SaatyLottie(
            assetName: mascotAsset == 'mascot_welcome.json'
                ? (DateTime.now().hour >= 23 || DateTime.now().hour < 5
                      ? 'mascot_sleeping.json'
                      : (DateTime.now().hour >= 5 && DateTime.now().hour < 10
                            ? 'mascot_coffee.json'
                            : (loggedSlots == 0 && DateTime.now().hour >= 16
                                  ? 'mascot_bored.json'
                                  : mascotAsset)))
                : mascotAsset,
            size: 60,
            animate: true,
            interactive: true,
            accessoryEmoji: settings.mascotAccessory,
            fallbackIcon: Icons.mood_rounded,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  moodText,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: moodColor,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(value: progress, minHeight: 8),
                ),
                const SizedBox(height: 4),
                Text(
                  'تقدّم اليوم: $loggedSlots من $totalSlots فترة',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
