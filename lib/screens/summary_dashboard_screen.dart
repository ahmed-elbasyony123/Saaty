import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../models/signal_coverage.dart';
import '../widgets/saaty_lottie.dart';
import '../widgets/share_feedback.dart';
import '../widgets/tactile_button.dart';

class SummaryDashboardScreen extends StatefulWidget {
  final List<JournalEntry> entries;
  final int streakDays;
  final String mascotAccessory;
  final int startHour;
  final int endHour;
  final int checkinIntervalHours;

  const SummaryDashboardScreen({
    super.key,
    required this.entries,
    required this.streakDays,
    this.mascotAccessory = '',
    this.startHour = 8,
    this.endHour = 23,
    this.checkinIntervalHours = 1,
  });

  @override
  State<SummaryDashboardScreen> createState() => _SummaryDashboardScreenState();
}

class _SummaryDashboardScreenState extends State<SummaryDashboardScreen> {
  bool _isWeekly = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final todayKey = formatDateKey(now);
    final weekCutoff = now.subtract(const Duration(days: 7));

    final scoped = widget.entries.where((e) {
      if (!_isWeekly) return e.date == todayKey;
      final dt = DateTime.tryParse(e.date);
      return dt != null && !dt.isBefore(weekCutoff);
    }).toList();

    // Hours are distinct (date, hour) slots: two entries inside one slot are
    // one hour of the day, not two.
    final slots = <String>{};
    for (final e in scoped) {
      slots.add('${e.date}#${e.hour}');
    }
    final totalHours = slots.length;
    final distractionHours = scoped.where((e) => e.category == 'تشتت').length;
    final productiveHours = (totalHours - distractionHours).clamp(0, 999);
    // No 0.0 average for an empty day: the number is absent, not zero.
    final focusScores =
        scoped.map((e) => e.focusScore).whereType<int>().toList();
    final double? avgFocus = focusScores.isEmpty
        ? null
        : focusScores.fold<int>(0, (s, v) => s + v) / focusScores.length;

    // Peak hour needs the same minimum as everywhere else: work/study hours
    // only, several of them, on more than one day.
    final coverage = SignalCoverage.from(
      entries: scoped,
      healthLogs: const [],
      now: now,
      windowDays: _isWeekly ? 7 : 1,
    );
    final int? peakHour = coverage.peakHourReady ? coverage.busiestHour : null;

    // Category breakdown
    final catCounts = <String, int>{};
    for (final e in scoped) {
      catCounts[e.category] = (catCounts[e.category] ?? 0) + 1;
    }
    final sortedCats = catCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final interval =
        normalizeCheckinInterval(widget.checkinIntervalHours);
    final expectedToday =
        expectedSlotsPerDay(widget.startHour, widget.endHour, interval);
    final dailyCompletion = expectedToday > 0
        ? (totalHours / expectedToday).clamp(0.0, 1.0)
        : 0.0;
    final dailyCompletionPct = (dailyCompletion * 100).round();

    final titleLabel = _isWeekly ? 'ملخص الأسبوع (آخر 7 أيام)' : 'ملخص نهاية اليوم';

    return Scaffold(
      appBar: AppBar(title: const Text('لوحة الملخص والإنجاز')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.today_rounded),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('ملخص اليوم', maxLines: 1, softWrap: false),
                ),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.date_range_rounded),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('ملخص الأسبوع', maxLines: 1, softWrap: false),
                ),
              ),
            ],
            selected: {_isWeekly},
            onSelectionChanged: (s) => setState(() => _isWeekly = s.first),
          ),
          const SizedBox(height: 16),

          // Hero Shareable Summary Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [cs.primary, cs.primary.withOpacity(0.78)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: cs.primary.withOpacity(0.28),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    SaatyLottie(
                      assetName: totalHours > 0 ? 'mascot_proud.json' : 'mascot_thinking.json', interactive: true,
                      size: 88,
                      accessoryEmoji: widget.mascotAccessory,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            titleLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            totalHours == 0
                                ? 'لم تسجّل ساعات بعد — ابدأ الآن!'
                                : 'أنجزت $productiveHours ساعة منتجة من أصل $totalHours س 🔥',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.92),
                              fontSize: 13,
                            ),
                          ),
                          if (!_isWeekly) ...[
                            const SizedBox(height: 4),
                            Text(
                              'فترات مسجّلة: $totalHours من $expectedToday ($dailyCompletionPct%)',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.85),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _miniMetric('الساعات', '$totalHours س'),
                    const SizedBox(width: 8),
                    _miniMetric('متوسط التركيز', avgFocus == null ? '—' : '${avgFocus.toStringAsFixed(1)}/4'),
                    const SizedBox(width: 8),
                    _miniMetric('السلسلة', '${widget.streakDays} يوم 🔥'),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _miniMetric(
                      'ساعة الذروة',
                      peakHour != null ? formatHourArabic(peakHour) : '—',
                    ),
                    const SizedBox(width: 8),
                    _miniMetric('ساعات التشتت', '$distractionHours س ⚠️'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Category Distribution
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: cs.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'توزيع وقتك بالتصنيف',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 12),
                  if (sortedCats.isEmpty)
                    const Text('لا توجد ساعات مسجّلة في هذه الفترة بعد.')
                  else
                    ...sortedCats.map((entry) {
                      final pct = totalHours > 0 ? entry.value / totalHours : 0.0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(entry.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                                Text('${entry.value} س (${(pct * 100).round()}%)'),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 8,
                                color: entry.key == 'تشتت' ? Colors.redAccent : cs.primary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          TactileButton(
            label: 'مشاركة بطاقة الإنجاز 📤',
            icon: Icons.share_rounded,
            color: const Color(0xFF58CC02),
            fullWidth: true,
            onPressed: () async {
              final shareText = [
                '⏱️ $titleLabel — تطبيق ساعتي',
                '✅ ساعات منتجة: $productiveHours س (إجمالي: $totalHours س)',
                '🔥 السلسلة الحالية: ${widget.streakDays} أيام',
                if (peakHour != null) '⚡ أعلى ساعة تركيز: ${formatHourArabic(peakHour)}',
                if (peakHour == null) '⚡ ساعة الذروة: محتاج 3 ساعات عمل/مذاكرة في نفس الساعة في يومين مختلفين',
                if (distractionHours > 0) '⚠️ ساعات التشتت: $distractionHours س',
                if (avgFocus != null) '📊 متوسط التركيز: ${avgFocus.toStringAsFixed(1)} / 4',
              ].join('\n');
              await shareTextWithFeedback(context, shareText);
            },
          ),
        ],
      ),
    );
  }

  Widget _miniMetric(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.16),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
