import 'package:flutter/material.dart';

import '../models/app_models.dart';

/// The colour one priority state wears.
///
/// P1 borrows the scheme's error tone, P2 the amber the app already uses for
/// a deadline that is slipping, P3 a cool teal, and P4 the muted body tone.
/// «بدون أولوية» gets the outline colour, never a rank's colour.
Color milestonePriorityColor(int? priority, ColorScheme cs) {
  switch (priority) {
    case 1:
      return cs.error;
    case 2:
      return const Color(0xFFB45309);
    case 3:
      return const Color(0xFF0891B2);
    case 4:
      return cs.onSurfaceVariant;
    default:
      return cs.outline;
  }
}

/// A picked priority, wrapped so "cleared" is not "dismissed".
///
/// `PopupMenuButton` reads a null item value as a cancel and never calls
/// `onSelected` for it, so a bare `int?` menu could set P1..P4 but never clear
/// one. The wrapper gives «بدون أولوية» a value of its own.
class MilestonePriorityChoice {
  const MilestonePriorityChoice(this.priority);

  final int? priority;
}

/// The P1..P4 chip on a subtask row.
///
/// With [onChanged] it is the one control that sets and clears a priority: a
/// tap opens the five options, and picking one is the write. Without it the
/// chip only reports the rank (the timer's picker shows what it will start on;
/// it does not edit).
///
/// A subtask with no priority shows a faint flag instead of a chip: it has no
/// rank, so it must not wear a `P` label (#100, criterion 8).
class MilestonePriorityChip extends StatelessWidget {
  const MilestonePriorityChip({
    super.key,
    required this.priority,
    this.onChanged,
  });

  final int? priority;

  /// Null makes the chip read-only.
  final ValueChanged<int?>? onChanged;

  Widget _body(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rank = milestonePriorityRank(priority);
    final isSet = priority != null;
    final tone = milestonePriorityColor(priority, cs);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isSet ? tone.withValues(alpha: 0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: isSet ? tone.withValues(alpha: 0.55) : cs.outlineVariant,
        ),
      ),
      child: isSet
          ? Text(
              'P$rank',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: tone,
              ),
            )
          : Icon(Icons.flag_outlined, size: 13, color: cs.outline),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    final onChanged = this.onChanged;
    if (onChanged == null) {
      return Tooltip(
        message: milestonePriorityLabel(priority),
        child: body,
      );
    }
    return PopupMenuButton<MilestonePriorityChoice>(
      tooltip: 'الأولوية',
      onSelected: (choice) => onChanged(choice.priority),
      itemBuilder: (_) => [
        for (final rank in milestonePriorities)
          PopupMenuItem<MilestonePriorityChoice>(
            value: MilestonePriorityChoice(rank),
            child: Row(
              children: [
                Icon(
                  Icons.flag_rounded,
                  size: 16,
                  color: milestonePriorityColor(
                    rank,
                    Theme.of(context).colorScheme,
                  ),
                ),
                const SizedBox(width: 8),
                Text(milestonePriorityLabel(rank)),
              ],
            ),
          ),
        const PopupMenuItem<MilestonePriorityChoice>(
          value: MilestonePriorityChoice(null),
          child: Text('بدون أولوية'),
        ),
      ],
      child: body,
    );
  }
}

/// The read-only rank marker the timer's picker puts beside a subtask.
///
/// Renders nothing at all when no priority is set: an unranked subtask is not
/// shown as if it had one.
class MilestonePriorityBadge extends StatelessWidget {
  const MilestonePriorityBadge({super.key, required this.priority});

  final int? priority;

  @override
  Widget build(BuildContext context) {
    if (priority == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tone = milestonePriorityColor(priority, cs);
    return Container(
      margin: const EdgeInsetsDirectional.only(end: 5),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'P${milestonePriorityRank(priority)}',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: tone,
        ),
      ),
    );
  }
}
