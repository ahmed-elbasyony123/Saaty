import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/ai_autopilot_service.dart';
import '../../services/weekly_stats_service.dart';
import 'insights_formatters.dart';

class RadarCardsSection extends StatelessWidget {
  final List<Goal> goals;
  final List<JournalEntry> entries;
  final List<JournalEntry> filteredEntries;
  final List<HealthLog> healthLogs;
  final ValueChanged<Goal> onFocusStaleGoal;
  final void Function(int focusMin, int breakMin) onApplyAdaptivePomodoro;

  const RadarCardsSection({
    super.key,
    required this.goals,
    required this.entries,
    required this.filteredEntries,
    required this.healthLogs,
    required this.onFocusStaleGoal,
    required this.onApplyAdaptivePomodoro,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final staleGoals = goals.where((g) => g.isStale).toList();
    final burnout = AiAutoPilotService.analyzeBurnout(
      entries,
      healthLogs: healthLogs,
    );
    final weekCompare = WeeklyStatsService.compare(entries);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Smart Goal Nudge (if any goal is stale 3+ days)
        if (staleGoals.isNotEmpty) ...[
          Card(
            elevation: 0,
            color: Colors.amber.shade50,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: Colors.amber.shade300),
            ),
            child: ListTile(
              leading: Icon(Icons.bolt_rounded, color: Colors.amber.shade800),
              title: Text(
                'تنبيه ذكي: "${staleGoals.first.title}" متوقف منذ ${staleGoals.first.staleDays} أيام',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.amber.shade900,
                ),
              ),
              subtitle: Text(
                'ابدأ بجلسة بومودورو واحدة (25 د) لإعادة الزخم.',
                style: TextStyle(fontSize: 12, color: Colors.amber.shade800),
              ),
              trailing: FilledButton(
                onPressed: () => onFocusStaleGoal(staleGoals.first),
                child: const Text('ابدأ'),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        // v6.5 Burnout Radar & Adaptive Pomodoro Card
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(
              color: burnout.riskScore >= 65
                  ? Colors.red.shade300
                  : burnout.riskScore >= 40
                  ? Colors.amber.shade400
                  : Colors.teal.shade300,
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.monitor_heart_outlined,
                      color: burnout.riskScore >= 65
                          ? Colors.red
                          : burnout.riskScore >= 40
                          ? Colors.amber.shade800
                          : Colors.teal,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'كاشف الإرهاق المبكر: ${burnout.level} (${burnout.riskScore}%)',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: burnout.riskScore / 100,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(8),
                  color: burnout.riskScore >= 65
                      ? Colors.red
                      : burnout.riskScore >= 40
                      ? Colors.amber
                      : Colors.teal,
                ),
                const SizedBox(height: 8),
                Text(burnout.explanation, style: const TextStyle(fontSize: 13)),
                if (burnout.mathBreakdown.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'تفاصيل الحساب الإحصائي الفعلي:',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ...burnout.mathBreakdown.map(
                          (line) => Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Text(
                              '• $line',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      onApplyAdaptivePomodoro(
                        burnout.recommendedFocusMin,
                        burnout.recommendedBreakMin,
                      );
                    },
                    icon: const Icon(Icons.auto_fix_high, size: 18),
                    label: Text(
                      'تطبيق ${burnout.recommendedFocusMin} د تركيز / ${burnout.recommendedBreakMin} د راحة',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Week vs last week compare card
        _buildWeekCompareCard(context, weekCompare),
        const SizedBox(height: 14),
        // v9.5 Distraction Radar Card
        Builder(
          builder: (context) {
            final distractions = filteredEntries
                .where((e) => e.category == 'تشتت')
                .toList();
            final byHour = <int, int>{};
            for (final d in distractions) {
              byHour[d.hour] = (byHour[d.hour] ?? 0) + 1;
            }
            int? worstHour;
            if (byHour.isNotEmpty) {
              final s = byHour.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value));
              worstHour = s.first.key;
            }
            return Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: Colors.red.shade200),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.red.shade50,
                      child: Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.red.shade600,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'رادار التشتت (${distractions.length} ساعات)',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            distractions.isEmpty
                                ? 'ممتاز! لم تُسجّل أي ساعة تشتت في هذه الفترة 🎯'
                                : 'أكتر وقت بيحصل فيه تشتت: ${formatHourArabic(worstHour!)} — جرّب تفعيل وضع Zen فيه.',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildWeekCompareCard(BuildContext context, WeekCompare c) {
    final cs = Theme.of(context).colorScheme;
    final hoursDelta = c.hoursDelta;
    final focusDelta = c.focusDelta;

    Widget row(String title, String value, String delta, Color deltaColor) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(value, style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 8),
            SizedBox(
              width: 64,
              child: Text(
                delta,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: deltaColor,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final hoursText = hoursDelta == 0
        ? 'ثابت'
        : '${hoursDelta > 0 ? '▲ +' : '▼ '}$hoursDelta س';
    final focusText = focusDelta.abs() < 0.05
        ? 'ثابت'
        : '${focusDelta > 0 ? '▲ +' : '▼ '}${focusDelta.toStringAsFixed(1)}';
    final good = const Color(0xFF16A34A);
    final bad = cs.error;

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
              'هذا الأسبوع مقابل الأسبوع الماضي',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 2),
            Text(
              'آخر 7 أيام مقارنة بالـ 7 أيام السابقة',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            row(
              'الساعات',
              '${c.thisWeek.hours} مقابل ${c.lastWeek.hours}',
              hoursText,
              hoursDelta > 0
                  ? good
                  : (hoursDelta < 0 ? bad : cs.onSurfaceVariant),
            ),
            row(
              'متوسط التركيز',
              '${c.thisWeek.avgFocus.toStringAsFixed(1)} مقابل ${c.lastWeek.avgFocus.toStringAsFixed(1)}',
              focusText,
              focusDelta > 0
                  ? good
                  : (focusDelta < 0 ? bad : cs.onSurfaceVariant),
            ),
            row(
              'أكثر تصنيف',
              '${c.thisWeek.topCategory ?? '—'} (السابق: ${c.lastWeek.topCategory ?? '—'})',
              '',
              cs.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
