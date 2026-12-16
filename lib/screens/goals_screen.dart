import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/google_calendar_sync_service.dart';

class GoalsScreen extends StatelessWidget {
  final List<Goal> goals;
  final void Function(Goal goal) onSaveGoal;
  final ValueChanged<String> onDeleteGoal;
  final void Function(String goalId, String milestoneId, bool done)
      onToggleMilestone;
  final ValueChanged<String> onAddHour;
  final ValueChanged<Goal> onFocusGoal;

  const GoalsScreen({
    super.key,
    required this.goals,
    required this.onSaveGoal,
    required this.onDeleteGoal,
    required this.onToggleMilestone,
    required this.onAddHour,
    required this.onFocusGoal,
  });

  void _openGoalDialog(BuildContext context, {Goal? existing}) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final hoursCtrl = TextEditingController(
      text: (existing?.targetHours ?? 10).toString(),
    );
    final milestonesCtrl = TextEditingController(
      text: (existing?.milestones ?? []).map((m) => m.text).join('\n'),
    );
    String category = existing?.category ?? 'عمل';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(existing != null ? 'تعديل الهدف' : 'هدف جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'عنوان الهدف',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: category,
                  decoration: const InputDecoration(
                    labelText: 'التصنيف',
                    border: OutlineInputBorder(),
                  ),
                  items: const ['عمل', 'دراسة', 'شخصي', 'صحة']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlgState(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: hoursCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الساعات المستهدفة',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: milestonesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'الخطوات الفرعية (سطر لكل خطوة)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final title = titleCtrl.text.trim();
                if (title.isEmpty) return;
                final goalId = existing?.id ??
                    'g_${DateTime.now().millisecondsSinceEpoch}';
                final targetH = int.tryParse(hoursCtrl.text.trim()) ?? 10;
                final lines = milestonesCtrl.text
                    .split('\n')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList();
                final milestones = <GoalMilestone>[];
                for (int i = 0; i < lines.length; i++) {
                  final prevList = (existing?.milestones ?? [])
                      .where((m) => m.text == lines[i])
                      .toList();
                  final prev = prevList.isNotEmpty ? prevList.first : null;
                  milestones.add(
                    prev ??
                        GoalMilestone(
                          id: 'm_${DateTime.now().millisecondsSinceEpoch}_$i',
                          goalId: goalId,
                          text: lines[i],
                        ),
                  );
                }
                final goal = Goal(
                  id: goalId,
                  title: title,
                  category: category,
                  targetHours: targetH.clamp(1, 500),
                  loggedHours: existing?.loggedHours ?? 0,
                  deadline: existing?.deadline ??
                      formatDateKey(
                        DateTime.now().add(const Duration(days: 14)),
                      ),
                  milestones: milestones,
                );
                onSaveGoal(goal);
                Navigator.of(ctx).pop();
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openGoalDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('هدف جديد'),
      ),
      body: goals.isEmpty
          ? const Center(child: Text('أضف أول هدف لك للبدء 🎯'))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
              itemCount: goals.length,
              itemBuilder: (context, index) {
                final g = goals[index];
                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: cs.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                g.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'إضافة لجوجل كالندر',
                              onPressed: () => GoogleCalendarSyncService
                                  .openGoalInGoogleCalendar(g),
                              icon: const Icon(Icons.calendar_month_outlined,
                                  size: 20),
                            ),
                            IconButton(
                              onPressed: () =>
                                  _openGoalDialog(context, existing: g),
                              icon: const Icon(Icons.edit_outlined, size: 20),
                            ),
                            IconButton(
                              onPressed: () => onDeleteGoal(g.id),
                              icon: const Icon(Icons.delete_outline, size: 20),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${g.category} • ${g.loggedHours} / ${g.targetHours} ساعة',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Text(
                              '${g.progressPercent}%',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: cs.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: g.progress,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        if (g.milestones.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          ...g.milestones.map(
                            (m) => CheckboxListTile(
                              value: m.done,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(
                                m.text,
                                style: TextStyle(
                                  decoration: m.done
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              onChanged: (v) =>
                                  onToggleMilestone(g.id, m.id, v ?? false),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () => onFocusGoal(g),
                              icon: const Icon(Icons.play_arrow, size: 18),
                              label: const Text('ابدأ العمل عليه'),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () => onAddHour(g.id),
                              child: const Text('+1 ساعة'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
