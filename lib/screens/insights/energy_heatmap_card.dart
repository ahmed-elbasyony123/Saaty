import 'package:flutter/material.dart';
import '../../models/app_models.dart';

class EnergyHeatmapCard extends StatelessWidget {
  final List<JournalEntry> entries;

  const EnergyHeatmapCard({super.key, required this.entries});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final buckets = [
      {'label': 'صباحاً (6-11)', 'min': 6, 'max': 11},
      {'label': 'ظهراً (12-15)', 'min': 12, 'max': 15},
      {'label': 'عصراً (16-19)', 'min': 16, 'max': 19},
      {'label': 'مساءً (20-23)', 'min': 20, 'max': 23},
    ];

    final days = List.generate(7, (i) => now.subtract(Duration(days: 6 - i)));

    Color scoreColor(double? avg) {
      if (avg == null)
        return Theme.of(context).colorScheme.surfaceContainerHighest;
      if (avg >= 3.5) return const Color(0xFF0F766E);
      if (avg >= 2.5) return const Color(0xFF14B8A6);
      if (avg >= 1.5) return const Color(0xFFF59E0B);
      return const Color(0xFFEF4444).withOpacity(0.65);
    }

    return Column(
      children: buckets.map((b) {
        final minH = b['min'] as int;
        final maxH = b['max'] as int;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              SizedBox(
                width: 92,
                child: Text(
                  b['label'] as String,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: days.map((d) {
                    final key = formatDateKey(d);
                    final matches = entries
                        .where(
                          (e) =>
                              e.date == key && e.hour >= minH && e.hour <= maxH,
                        )
                        .toList();
                    // Entries with no mood contribute nothing rather than a
                    // made-up middle score.
                    final scores =
                        matches.map((e) => e.focusScore).whereType<int>().toList();
                    final double? avg = scores.isEmpty
                        ? null
                        : scores.fold<int>(0, (s, v) => s + v) / scores.length;
                    return Expanded(
                      child: Container(
                        height: 26,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: scoreColor(avg),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
