import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../widgets/saaty_lottie.dart';
import '../services/ai_autopilot_service.dart';
import '../services/ai_reflection_service.dart';
import '../services/weekly_stats_service.dart';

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
  WeeklyReflection? _reflection;
  bool _loadingAi = false;

  static const _catColors = <String, Color>{
    'عمل': Color(0xFF0F766E),
    'دراسة': Color(0xFF4F46E5),
    'شخصي': Color(0xFFD97706),
    'صحة': Color(0xFF16A34A),
    'راحة': Color(0xFF78716C),
    'تشتت': Color(0xFFEF4444),
  };

  /// Palette for custom categories. The pick is stable for the same name.
  static const _customPalette = <Color>[
    Color(0xFF0284C7),
    Color(0xFF9333EA),
    Color(0xFFDB2777),
    Color(0xFFCA8A04),
    Color(0xFF0D9488),
    Color(0xFFEA580C),
    Color(0xFF65A30D),
    Color(0xFF7C3AED),
  ];

  Color _colorFor(String category) {
    final known = _catColors[category];
    if (known != null) return known;
    final sum = category.codeUnits.fold<int>(0, (a, b) => a + b);
    return _customPalette[sum % _customPalette.length];
  }

  @override
  void initState() {
    super.initState();
    _loadReflection();
  }

  Future<void> _loadReflection() async {
    setState(() => _loadingAi = true);
    final res = await AiReflectionService.generate(
      entries: widget.entries,
      goals: widget.goals,
      settings: widget.settings,
    );
    if (mounted) {
      setState(() {
        _reflection = res;
        _loadingAi = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cutoff = DateTime.now().subtract(Duration(days: _rangeDays));
    final filtered = widget.entries.where((e) {
      final dt = DateTime.tryParse(e.date);
      return dt != null && !dt.isBefore(cutoff);
    }).toList();

    final catCounts = <String, int>{};
    for (final e in filtered) {
      catCounts[e.category] = (catCounts[e.category] ?? 0) + 1;
    }

    final staleGoals = widget.goals.where((g) => g.isStale).toList();
    final burnout = AiAutoPilotService.analyzeBurnout(widget.entries, healthLogs: widget.healthLogs);
    final weekCompare = WeeklyStatsService.compare(widget.entries);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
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
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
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
        if (widget.onOpenSummary != null || widget.onOpenHealthCoach != null) ...[
          Row(
            children: [
              if (widget.onOpenSummary != null)
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: widget.onOpenSummary,
                      icon: const Icon(Icons.dashboard_customize_rounded, size: 18),
                      label: const Text('ملخص اليوم'),
                    ),
                  ),
                ),
              if (widget.onOpenSummary != null && widget.onOpenHealthCoach != null)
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
                onPressed: () => widget.onFocusStaleGoal(staleGoals.first),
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
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        ...burnout.mathBreakdown.map(
                          (line) => Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Text('• $line', style: const TextStyle(fontSize: 11)),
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
                      widget.onApplyAdaptivePomodoro(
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
            final distractions = filtered.where((e) => e.category == 'تشتت').toList();
            final byHour = <int, int>{};
            for (final d in distractions) {
              byHour[d.hour] = (byHour[d.hour] ?? 0) + 1;
            }
            int? worstHour;
            if (byHour.isNotEmpty) {
              final s = byHour.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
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
                      child: Icon(Icons.warning_amber_rounded, color: Colors.red.shade600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'رادار التشتت (${distractions.length} ساعات)',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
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
        const SizedBox(height: 14),
        // AI Weekly Reflection Card
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: cs.primary.withOpacity(0.4), width: 1.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_awesome, color: cs.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'المراجعة الأسبوعية الذكية',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تحديث التحليل',
                      onPressed: _loadingAi ? null : _loadReflection,
                      icon: const Icon(Icons.refresh, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_loadingAi || _reflection == null)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  Text(
                    _reflection!.headline,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._reflection!.highlights.map(
                    (h) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $h', style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                  const Divider(height: 18),
                  Text(
                    '⚡ ${_reflection!.peakInsight}',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '💡 ${_reflection!.nextWeekTip}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Category Distribution Donut Chart (fl_chart)
        Card(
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
                  'توزيع ساعاتك حسب التصنيف',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 16),
                if (catCounts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('لا توجد بيانات كافية في هذه الفترة.')),
                  )
                else
                  SizedBox(
                    height: 190,
                    child: Row(
                      children: [
                        Expanded(
                          child: PieChart(
                            PieChartData(
                              centerSpaceRadius: 38,
                              sectionsSpace: 3,
                              sections: catCounts.entries.map((entry) {
                                final pct = ((entry.value / filtered.length) * 100)
                                    .round();
                                return PieChartSectionData(
                                  value: entry.value.toDouble(),
                                  title: '$pct%',
                                  radius: 46,
                                  color: _colorFor(entry.key),
                                  titleStyle: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: catCounts.entries.map((entry) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: _colorFor(entry.key),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${entry.key} (${entry.value} س)',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Energy & Focus Heatmap (Time-of-day x Last 7 Days)
        Card(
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
                  'خريطة الطاقة والتركيز',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'كلما كان اللون أغمق، كان تركيزك أعلى في تلك الفترة',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                _buildEnergyHeatmap(context),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Goal & Subtask Time Breakdown
        _buildGoalTimeBreakdownCard(context),
        const SizedBox(height: 16),

        // Pomodoro Session History
        _buildPomodoroHistoryCard(context),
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
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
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
              hoursDelta > 0 ? good : (hoursDelta < 0 ? bad : cs.onSurfaceVariant),
            ),
            row(
              'متوسط التركيز',
              '${c.thisWeek.avgFocus.toStringAsFixed(1)} مقابل ${c.lastWeek.avgFocus.toStringAsFixed(1)}',
              focusText,
              focusDelta > 0 ? good : (focusDelta < 0 ? bad : cs.onSurfaceVariant),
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

  Widget _buildEnergyHeatmap(BuildContext context) {
    final now = DateTime.now();
    final buckets = [
      {'label': 'صباحاً (6-11)', 'min': 6, 'max': 11},
      {'label': 'ظهراً (12-15)', 'min': 12, 'max': 15},
      {'label': 'عصراً (16-19)', 'min': 16, 'max': 19},
      {'label': 'مساءً (20-23)', 'min': 20, 'max': 23},
    ];

    final days = List.generate(
      7,
      (i) => now.subtract(Duration(days: 6 - i)),
    );

    Color scoreColor(double? avg) {
      if (avg == null) return Theme.of(context).colorScheme.surfaceContainerHighest;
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
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: days.map((d) {
                    final key = formatDateKey(d);
                    final matches = widget.entries
                        .where((e) => e.date == key && e.hour >= minH && e.hour <= maxH)
                        .toList();
                    final double? avg = matches.isEmpty
                        ? null
                        : matches.fold<int>(0, (s, e) => s + e.focusScore) /
                            matches.length;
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

  String _fmtDuration(int totalMinutes) {
    if (totalMinutes < 60) return '$totalMinutes د';
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return m == 0 ? '$h س' : '$h س $m د';
  }

  Widget _buildGoalTimeBreakdownCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final goalsWithTime = widget.goals
        .where((g) =>
            g.totalLoggedMinutes > 0 ||
            g.milestones.any((m) => m.spentMinutes > 0))
        .toList()
      ..sort((a, b) => b.totalLoggedMinutes.compareTo(a.totalLoggedMinutes));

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
                              _fmtDuration(totalMin),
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
                        ...activeMilestones.map((m) => Padding(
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
                                    _fmtDuration(m.spentMinutes),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              ),
                            )),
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

  Widget _buildPomodoroHistoryCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sessions = widget.pomodoroSessions;
    final totalMinutes =
        sessions.fold<int>(0, (sum, s) => sum + s.durationMinutes);
    final goalMap = {for (final g in widget.goals) g.id: g};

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
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '🍅 سجل جلسات البومودورو',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                if (sessions.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cs.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${sessions.length} جلسة • ${_fmtDuration(totalMinutes)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'الجلسات الحية تمنح XP، بينما الجلسات اليدوية تُسجل للوقت فقط بدون XP',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (sessions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'لا توجد جلسات بومودورو مسجلة بعد. ابدأ أول جلسة من الرئيسية!',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
              )
            else
              ...sessions.take(30).map((session) {
                final goal =
                    session.goalId != null ? goalMap[session.goalId!] : null;
                GoalMilestone? milestone;
                if (goal != null && session.milestoneId != null) {
                  for (final m in goal.milestones) {
                    if (m.id == session.milestoneId) {
                      milestone = m;
                      break;
                    }
                  }
                }
                final titleText = session.taskText.trim().isNotEmpty
                    ? session.taskText.trim()
                    : (goal?.title ?? 'جلسة تركيز');
                final subtitleParts = <String>[
                  session.date,
                  '${session.durationMinutes} د',
                  if (goal != null && titleText != goal.title) goal.title,
                  if (milestone != null) milestone.text,
                ];
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: session.isManual
                              ? cs.surfaceContainerHighest
                              : cs.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          session.isManual
                              ? Icons.edit_calendar_rounded
                              : (session.hardMode
                                  ? Icons.lock_rounded
                                  : Icons.timer_rounded),
                          size: 20,
                          color: session.isManual
                              ? cs.onSurfaceVariant
                              : cs.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              titleText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitleParts.join(' • '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: session.isManual
                                  ? cs.surfaceContainerHighest
                                  : const Color(0xFF16A34A).withOpacity(0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              session.isManual
                                  ? 'يدوية • 0 XP'
                                  : '+${session.xpEarned} XP',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: session.isManual
                                    ? cs.onSurfaceVariant
                                    : const Color(0xFF15803D),
                              ),
                            ),
                          ),
                          if (widget.onDeletePomodoroSession != null)
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (dCtx) => AlertDialog(
                                    title: const Text('حذف جلسة البومودورو؟'),
                                    content: Text(
                                      'سيتم حذف جلسة ${session.durationMinutes} دقيقة وخصم وقتها من الهدف المرتبط.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(dCtx).pop(false),
                                        child: const Text('إلغاء'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.of(dCtx).pop(true),
                                        child: const Text('حذف'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await widget.onDeletePomodoroSession!(
                                    session,
                                  );
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: cs.error,
                                ),
                              ),
                            ),
                        ],
                      ),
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
