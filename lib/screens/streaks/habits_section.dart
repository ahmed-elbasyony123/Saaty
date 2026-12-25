import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../services/haptic_service.dart';

/// The habit tracker: the fourth sub-tab inside السلسلة (#103).
///
/// A habit is the one thing on this screen the user defines and the app only
/// witnesses, so the composition stays deliberately plain: one card per habit,
/// the current Monday-first week as seven cells, and the progress against the
/// weekly target («3 من 4»). Tapping today's cell ticks it; the other six days
/// are read-only in v1.
class HabitsSection extends StatelessWidget {
  final List<HabitWeek> weeks;
  final List<Habit> archived;
  final void Function(Habit habit) onToggleToday;
  final VoidCallback onCreate;
  final void Function(Habit habit) onEdit;
  final void Function(Habit habit) onArchive;
  final void Function(Habit habit) onDelete;

  const HabitsSection({
    super.key,
    required this.weeks,
    this.archived = const [],
    required this.onToggleToday,
    required this.onCreate,
    required this.onEdit,
    required this.onArchive,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.repeat_rounded, size: 20),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'العادات',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () {
                HapticService.tap();
                onCreate();
              },
              icon: const Icon(Icons.add, size: 18),
              label: const Text('عادة جديدة'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (weeks.isEmpty)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: cs.outlineVariant),
            ),
            child: const Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'لسه مفيش عادات. أضف حاجة بتعملها بشكل متكرر — «رياضة 3 مرات في الأسبوع»، «قراءة كل يوم» — وعلّم عليها بضغطة واحدة.',
              ),
            ),
          )
        else
          for (final week in weeks) _HabitCard(
            week: week,
            onToggleToday: () => onToggleToday(week.habit),
            onEdit: () => onEdit(week.habit),
            onArchive: () => onArchive(week.habit),
            onDelete: () => onDelete(week.habit),
          ),
        if (archived.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'مؤرشفة (${archived.length})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final habit in archived)
                Chip(
                  label: Text(
                    '${habit.emoji == null ? '' : '${habit.emoji} '}${habit.name}',
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _HabitCard extends StatelessWidget {
  final HabitWeek week;
  final VoidCallback onToggleToday;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final VoidCallback onDelete;

  const _HabitCard({
    required this.week,
    required this.onToggleToday,
    required this.onEdit,
    required this.onArchive,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final habit = week.habit;
    final todayDone = week.days.any((d) => d.isToday && d.done);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (habit.emoji != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      habit.emoji!,
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                Expanded(
                  child: Text(
                    habit.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: week.isMet
                        ? cs.primaryContainer.withOpacity(0.7)
                        : cs.surfaceContainerHighest.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    week.isMet
                        ? 'تم ✅ ${week.progressLabel}'
                        : week.progressLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: week.isMet ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات',
                  onSelected: (value) {
                    HapticService.tap();
                    switch (value) {
                      case 'edit':
                        onEdit();
                      case 'archive':
                        onArchive();
                      case 'delete':
                        onDelete();
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('تعديل')),
                    PopupMenuItem(value: 'archive', child: Text('أرشفة')),
                    PopupMenuItem(value: 'delete', child: Text('حذف')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < week.days.length; i++)
                  Expanded(
                    child: _DayCell(
                      day: week.days[i],
                      label: HabitWeek.weekdayShortLabels[i],
                      onTap: week.days[i].isToday ? onToggleToday : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              todayDone
                  ? 'تم النهاردة — اضغط تاني لو عايز تشيلها'
                  : 'اضغط على النهاردة عشان تسجّلها',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  final HabitDay day;
  final String label;
  final VoidCallback? onTap;

  const _DayCell({required this.day, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final filled = day.done;
    return Semantics(
      button: onTap != null,
      label: '${day.dateKey} ${filled ? 'مسجّلة' : 'مش مسجّلة'}',
      child: InkWell(
        key: ValueKey('habit-day-${day.dateKey}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: day.isToday ? cs.primary : cs.onSurfaceVariant,
                  fontWeight: day.isToday ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: filled ? cs.primary : Colors.transparent,
                  border: Border.all(
                    color: day.isToday ? cs.primary : cs.outlineVariant,
                    width: day.isToday ? 2 : 1,
                  ),
                ),
                child: filled
                    ? Icon(Icons.check, size: 16, color: cs.onPrimary)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
