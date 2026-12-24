import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/ai_reflection_service.dart';

class WeeklyReflectionCard extends StatefulWidget {
  final List<JournalEntry> entries;
  final List<Goal> goals;
  final AppSettings settings;

  const WeeklyReflectionCard({
    super.key,
    required this.entries,
    required this.goals,
    required this.settings,
  });

  @override
  State<WeeklyReflectionCard> createState() => WeeklyReflectionCardState();
}

class WeeklyReflectionCardState extends State<WeeklyReflectionCard> {
  List<JournalEntry> get entries => widget.entries;
  List<Goal> get goals => widget.goals;
  AppSettings get settings => widget.settings;

  WeeklyReflection? _reflection;
  bool _loadingAi = false;

  @override
  void initState() {
    super.initState();
    _loadReflection();
  }

  Future<void> _loadReflection() async {
    setState(() => _loadingAi = true);
    final res = await AiReflectionService.generate(
      entries: entries,
      goals: goals,
      settings: settings,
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

    return Card(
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
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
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
              // An empty field is absent, not an "⚡ " with nothing after it.
              if (_reflection!.peakInsight.trim().isNotEmpty) ...[
                const Divider(height: 18),
                Text(
                  '⚡ ${_reflection!.peakInsight}',
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (_reflection!.nextWeekTip.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '💡 ${_reflection!.nextWeekTip}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
