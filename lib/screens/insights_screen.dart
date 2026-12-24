import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../widgets/saaty_lottie.dart';
import 'insights/category_donut_card.dart';
import 'insights/energy_heatmap_card.dart';
import 'insights/goal_time_breakdown_card.dart';
import 'insights/pomodoro_history_card.dart';
import 'insights/radar_cards_section.dart';
import 'insights/weekly_reflection_card.dart';

/// Insights entry screen: keeps the range switcher and assembles the
/// screen-private cards in `lib/screens/insights/`.
class InsightsScreen extends StatefulWidget {
  final List<JournalEntry> entries;
  final List<Goal> goals;
  final List<HealthLog> healthLogs;
  final List<PomodoroSession> pomodoroSessions;
  final Future<void> Function(PomodoroSession session)? onDeletePomodoroSession;
  final AppSettings settings;
  final ValueChanged<Goal> onFocusStaleGoal;
  final void Function(int focusMin, int breakMin) onApplyAdaptivePomodoro;
  final VoidCallback? onOpenSummary;
  final VoidCallback? onOpenHealthCoach;

  const InsightsScreen({
    super.key,
    required this.entries,
    required this.goals,
    this.healthLogs = const [],
    this.pomodoroSessions = const [],
    this.onDeletePomodoroSession,
    required this.settings,
    required this.onFocusStaleGoal,
    required this.onApplyAdaptivePomodoro,
    this.onOpenSummary,
    this.onOpenHealthCoach,
  });

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  int _rangeDays = 7;

  @override
  Widget build(BuildContext context) {
    final cutoff = DateTime.now().subtract(Duration(days: _rangeDays));
    final filtered = widget.entries.where((e) {
      final dt = DateTime.tryParse(e.date);
      return dt != null && !dt.isBefore(cutoff);
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: const Row(
            children: [
              SaatyLottie(
                assetName: 'mascot_thinking.json',
                size: 56,
                moodOverride: SaatyMood.thinking,
                interactive: true,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ساعو يحلل أنماط تركيزك 💡',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'اكتشف أفضل ساعات إنتاجيتك وتوزيع وقتك الأسبوعي',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (widget.onOpenSummary != null ||
            widget.onOpenHealthCoach != null) ...[
          Row(
            children: [
              if (widget.onOpenSummary != null)
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: widget.onOpenSummary,
                      icon: const Icon(
                        Icons.dashboard_customize_rounded,
                        size: 18,
                      ),
                      label: const Text('ملخص اليوم'),
                    ),
                  ),
                ),
              if (widget.onOpenSummary != null &&
                  widget.onOpenHealthCoach != null)
                const SizedBox(width: 8),
              if (widget.onOpenHealthCoach != null)
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: widget.onOpenHealthCoach,
                      icon: const Icon(Icons.psychology_alt_rounded, size: 18),
                      label: const Text('المدرب الصحي'),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        // Range Switcher
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'تحليلات الإنتاجية والطاقة',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
            const SizedBox(height: 10),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 7, label: Text('آخر 7 أيام')),
                ButtonSegment(value: 30, label: Text('آخر 30 يوم')),
              ],
              selected: {_rangeDays},
              onSelectionChanged: (s) => setState(() => _rangeDays = s.first),
            ),
          ],
        ),
        const SizedBox(height: 14),
        RadarCardsSection(
          goals: widget.goals,
          entries: widget.entries,
          filteredEntries: filtered,
          healthLogs: widget.healthLogs,
          onFocusStaleGoal: widget.onFocusStaleGoal,
          onApplyAdaptivePomodoro: widget.onApplyAdaptivePomodoro,
        ),
        const SizedBox(height: 14),
        WeeklyReflectionCard(
          entries: widget.entries,
          goals: widget.goals,
          settings: widget.settings,
        ),
        const SizedBox(height: 16),
        CategoryDonutCard(entries: filtered),
        const SizedBox(height: 16),
        EnergyHeatmapCard(entries: widget.entries),
        const SizedBox(height: 16),
        GoalTimeBreakdownCard(goals: widget.goals),
        const SizedBox(height: 16),
        PomodoroHistoryCard(
          goals: widget.goals,
          sessions: widget.pomodoroSessions,
          onDeletePomodoroSession: widget.onDeletePomodoroSession,
        ),
      ],
    );
  }
}
