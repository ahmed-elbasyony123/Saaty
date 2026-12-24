import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../models/signal_coverage.dart';
import '../../services/taxonomy_service.dart';
import 'package:fl_chart/fl_chart.dart';

class CategoryDonutCard extends StatelessWidget {
  final List<JournalEntry> entries;

  const CategoryDonutCard({super.key, required this.entries});

  static const _catColors = <String, Color>{
    'عمل': Color(0xFF0F766E),
    'دراسة': Color(0xFF4F46E5),
    'شخصي': Color(0xFFD97706),
    'صحة': Color(0xFF16A34A),
    'راحة': Color(0xFF78716C),
    'تشتت': Color(0xFFEF4444),
    TaxonomyService.uncategorized: Color(0xFF6B7280),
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
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Distinct (date, hour) slots, so a category is measured in hours of the
    // day and not in number of entries.
    final slotKeys = <String, Set<String>>{};
    for (final e in entries) {
      slotKeys.putIfAbsent(e.category, () => <String>{}).add('${e.date}#${e.hour}');
    }
    final catCounts = <String, int>{
      for (final entry in slotKeys.entries) entry.key: entry.value.length,
    };
    final totalSlots = catCounts.values.fold<int>(0, (a, b) => a + b);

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
              'توزيع ساعاتك حسب التصنيف',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 16),
            if (catCounts.isEmpty ||
                totalSlots < SignalThresholds.categoryDonutEntries)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    catCounts.isEmpty
                        ? 'محتاجين ${SignalThresholds.categoryDonutEntries} ساعات مسجّلة على الأقل عشان نوريك التوزيع. عندك: 0.'
                        : 'محتاجين ${SignalThresholds.categoryDonutEntries} ساعات مسجّلة على الأقل عشان نوريك التوزيع. عندك: $totalSlots.',
                    textAlign: TextAlign.center,
                  ),
                ),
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
                            final pct = ((entry.value / totalSlots) * 100)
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
                                '${entry.key} (${entry.value} ساعة)',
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
    );
  }
}
