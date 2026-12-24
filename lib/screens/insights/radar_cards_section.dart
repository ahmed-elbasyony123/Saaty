import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../models/signal_coverage.dart';
import '../../services/ai_autopilot_service.dart';
import '../../services/weekly_stats_service.dart';
import '../../widgets/signal_collecting_card.dart';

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
        // Smart Goal Nudge (only for a goal that was actually worked on before)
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
        // v6.5 Burnout Radar & Adaptive Pomodoro Card.
        // Below the per-component minimums it renders the collecting state and
        // no score at all: there is no constant score, no invented sleep
        // average and no penalty for the absence of rest data.
        if (burnout.isCollecting)
          SignalCollectingCard(
            title: 'كاشف الإرهاق المبكر',
            message: burnout.collectingMessage,
            icon: Icons.monitor_heart_outlined,
            accent: cs.primary,
          )
        else
          _buildBurnoutCard(context, burnout.report!),
        const SizedBox(height: 14),
        // Week vs last week compare card
        _buildWeekCompareCard(context, weekCompare),
        const SizedBox(height: 14),
        // v9.5 Distraction Radar Card
        _buildDistractionCard(context, filteredEntries),
      ],
    );
  }

  Widget _buildBurnoutCard(BuildContext context, BurnoutReport report) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: report.riskScore >= 65
              ? Colors.red.shade300
              : report.riskScore >= 40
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
                  color: report.riskScore >= 65
                      ? Colors.red
                      : report.riskScore >= 40
                          ? Colors.amber.shade800
                          : Colors.teal,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    // An index out of 100, not a percentage of anything.
                    'كاشف الإرهاق المبكر: ${report.level} (مؤشر ${report.riskScore} من 100)',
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
              value: report.riskScore / 100,
              minHeight: 7,
              borderRadius: BorderRadius.circular(8),
              color: report.riskScore >= 65
                  ? Colors.red
                  : report.riskScore >= 40
                      ? Colors.amber
                      : Colors.teal,
            ),
            const SizedBox(height: 8),
            Text(report.explanation, style: const TextStyle(fontSize: 13)),
            if (report.mathBreakdown.isNotEmpty) ...[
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
                      // Weights, published as weights.
                      'تفاصيل المؤشر (أوزان ثابتة، مش حساب إحصائي):',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...report.mathBreakdown.map(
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
                    report.recommendedFocusMin,
                    report.recommendedBreakMin,
                  );
                },
                icon: const Icon(Icons.auto_fix_high, size: 18),
                label: Text(
                  'تطبيق ${report.recommendedFocusMin} د تركيز / ${report.recommendedBreakMin} د راحة',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeekCompareCard(BuildContext context, WeekCompare c) {
    final cs = Theme.of(context).colorScheme;
    if (!c.isComparable) {
      // An empty week is not a 0.0 baseline, so there is no delta to show.
      return SignalCollectingCard(
        title: 'هذا الأسبوع مقابل الأسبوع الماضي',
        message: c.collectingMessage,
        icon: Icons.compare_arrows_rounded,
        accent: cs.primary,
      );
    }

    final hoursDelta = c.hoursDelta ?? 0;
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
    final focusText = focusDelta == null
        ? '—'
        : focusDelta.abs() < 0.05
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
              'آخر 7 أيام مقارنة بالـ 7 أيام السابقة — '
              '${c.thisWeek.loggedDays} و${c.lastWeek.loggedDays} يوم مسجّل',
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
              '${c.thisWeek.avgFocus?.toStringAsFixed(1) ?? '—'} مقابل ${c.lastWeek.avgFocus?.toStringAsFixed(1) ?? '—'}',
              focusText,
              (focusDelta ?? 0) > 0
                  ? good
                  : ((focusDelta ?? 0) < 0 ? bad : cs.onSurfaceVariant),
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

  Widget _buildDistractionCard(
    BuildContext context,
    List<JournalEntry> visibleEntries,
  ) {
    final cs = Theme.of(context).colorScheme;
    final distractions =
        visibleEntries.where((e) => e.category == kDistractionCategory).toList();
    final byHour = <int, int>{};
    final daysByHour = <int, Set<String>>{};
    for (final d in distractions) {
      byHour[d.hour] = (byHour[d.hour] ?? 0) + 1;
      daysByHour.putIfAbsent(d.hour, () => <String>{}).add(d.date);
    }

    int? worstHour;
    var worstCount = 0;
    var worstDays = 0;
    final hours = byHour.keys.toList()..sort();
    for (final h in hours) {
      final count = byHour[h]!;
      if (count > worstCount) {
        worstCount = count;
        worstDays = daysByHour[h]!.length;
        worstHour = h;
      }
    }
    final ready = worstHour != null &&
        worstCount >= SignalThresholds.distractionEntries &&
        worstDays >= SignalThresholds.distractionDistinctDays;

    final body = ready
        ? 'أكتر وقت بيحصل فيه تشتت: ${formatHourArabic(worstHour)} ($worstCount ساعة في $worstDays أيام) — جرّب تفعيل وضع Zen فيه.'
        : distractions.isEmpty
            ? 'مفيش ساعات تشتت مسجّلة في الفترة دي. ده مش دليل إنك مش بتتشتت — سجّل ساعتك عشان نعرف.'
            : 'سجّلت ${distractions.length} ساعة تشتت. لما توصل ${SignalThresholds.distractionEntries} في نفس الساعة هنقولك أكتر وقت بتتشتت فيه.';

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
                    'رادار التشتت (${distractions.length} ساعة مسجّلة)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(body, style: TextStyle(fontSize: 12, color: cs.onSurface)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
