import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/haptic_service.dart';
import '../services/recurrence_service.dart';

/// A picked repeat rule, wrapped so "cleared" is not "dismissed".
///
/// `showDialog` returning null means the user backed out, while
/// `MilestoneRecurrenceChoice(null)` means they chose «بدون تكرار». Without the
/// wrapper the two would be the same value and a rule could be cleared by
/// accident.
class MilestoneRecurrenceChoice {
  const MilestoneRecurrenceChoice(this.rule);

  final RecurrenceRule? rule;
}

/// The repeat chip on a subtask row.
///
/// With [onChanged] it is the one control that sets and clears a rule: a tap
/// opens the picker, and saving is the write. Without it the chip only reports
/// the rule (the timer's picker shows what the subtask does; it does not edit).
///
/// A subtask with no rule shows a faint repeat icon rather than a label: it does
/// not repeat, so it must not wear a period it never had.
class MilestoneRecurrenceChip extends StatelessWidget {
  const MilestoneRecurrenceChip({
    super.key,
    required this.recurrence,
    this.onChanged,
  });

  final RecurrenceRule? recurrence;

  /// Null makes the chip read-only.
  final ValueChanged<RecurrenceRule?>? onChanged;

  Future<void> _pick(BuildContext context) async {
    final onChanged = this.onChanged;
    if (onChanged == null) return;
    HapticService.tap();
    final choice = await showMilestoneRecurrencePicker(
      context,
      current: recurrence,
    );
    if (choice == null) return;
    onChanged(choice.rule);
  }

  Widget _body(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rule = recurrence;
    final isSet = rule != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isSet ? cs.primary.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: isSet
              ? cs.primary.withValues(alpha: 0.5)
              : cs.outlineVariant,
        ),
      ),
      child: isSet
          ? Text(
              RecurrenceService.shortLabel(rule),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: cs.primary,
              ),
            )
          : Icon(Icons.repeat_rounded, size: 13, color: cs.outline),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    final onChanged = this.onChanged;
    if (onChanged == null) {
      return Tooltip(
        message: recurrence == null
            ? 'مش متكررة'
            : RecurrenceService.label(recurrence!),
        child: body,
      );
    }
    return Tooltip(
      message: recurrence == null
          ? 'تتكرار؟'
          : RecurrenceService.label(recurrence!),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: () => _pick(context),
        child: body,
      ),
    );
  }
}

/// The read-only rule marker the timer's picker puts beside a subtask.
///
/// Renders nothing at all when the subtask does not repeat.
class MilestoneRecurrenceBadge extends StatelessWidget {
  const MilestoneRecurrenceBadge({super.key, required this.recurrence});

  final RecurrenceRule? recurrence;

  @override
  Widget build(BuildContext context) {
    final rule = recurrence;
    if (rule == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsetsDirectional.only(end: 5),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        RecurrenceService.shortLabel(rule),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: cs.primary,
        ),
      ),
    );
  }
}

/// The picker: no rule, daily, weekly (one or more weekdays), every N days, or
/// monthly on a day of month.
///
/// Returns null when the user backs out, so a dismissed picker never clears an
/// existing rule.
Future<MilestoneRecurrenceChoice?> showMilestoneRecurrencePicker(
  BuildContext context, {
  RecurrenceRule? current,
}) {
  return showDialog<MilestoneRecurrenceChoice>(
    context: context,
    builder: (_) => _RecurrencePickerDialog(current: current),
  );
}

class _RecurrencePickerDialog extends StatefulWidget {
  const _RecurrencePickerDialog({required this.current});

  final RecurrenceRule? current;

  @override
  State<_RecurrencePickerDialog> createState() => _RecurrencePickerDialogState();
}

class _RecurrencePickerDialogState extends State<_RecurrencePickerDialog> {
  late RecurrenceKind? _kind = widget.current?.kind;
  late Set<int> _weekdays = {
    ...?widget.current?.weekdays,
  };
  late int _intervalDays = widget.current?.kind == RecurrenceKind.everyNDays
      ? widget.current!.intervalDays
      : 2;
  late int _dayOfMonth = widget.current?.kind == RecurrenceKind.monthly
      ? widget.current!.dayOfMonth
      : 1;
  late int _intervalMonths =
      widget.current?.kind == RecurrenceKind.everyNMonths
      ? widget.current!.intervalMonths
      : 2;

  /// The rule the current choices describe, or null when they do not describe
  /// one (weekly with no weekday picked).
  RecurrenceRule? get _rule {
    switch (_kind) {
      case null:
        return null;
      case RecurrenceKind.daily:
        return RecurrenceRule.daily;
      case RecurrenceKind.weekly:
        if (_weekdays.isEmpty) return null;
        return RecurrenceRule.weekly(_weekdays);
      case RecurrenceKind.everyNDays:
        return RecurrenceRule.everyNDays(_intervalDays);
      case RecurrenceKind.monthly:
        return RecurrenceRule.monthly(_dayOfMonth);
      case RecurrenceKind.everyNMonths:
        return RecurrenceRule.everyNMonths(_intervalMonths);
    }
  }

  Widget _kindTile(String label, RecurrenceKind? kind, IconData icon) {
    final selected = _kind == kind;
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 20),
      title: Text(label),
      trailing: selected
          ? Icon(Icons.check_rounded,
              size: 18, color: Theme.of(context).colorScheme.primary)
          : null,
      selected: selected,
      onTap: () {
        HapticService.select();
        setState(() => _kind = kind);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rule = _rule;
    final canSave = _kind == null || rule != null;
    return AlertDialog(
      title: const Text('تكرار المهمة'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kindTile('بدون تكرار', null, Icons.block_rounded),
              _kindTile('كل يوم', RecurrenceKind.daily, Icons.today_rounded),
              _kindTile('أسبوعي', RecurrenceKind.weekly, Icons.view_week_rounded),
              if (_kind == RecurrenceKind.weekly) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (var day = 1; day <= 7; day++)
                      FilterChip(
                        label: Text(
                          kArabicWeekdayNames[day - 1],
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected: _weekdays.contains(day),
                        onSelected: (on) => setState(() {
                          if (on) {
                            _weekdays.add(day);
                          } else {
                            _weekdays.remove(day);
                          }
                        }),
                      ),
                  ],
                ),
                if (_weekdays.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'اختار يوم واحد على الأقل',
                      style: TextStyle(fontSize: 11, color: cs.error),
                    ),
                  ),
                const SizedBox(height: 6),
              ],
              _kindTile(
                'كل عدد أيام',
                RecurrenceKind.everyNDays,
                Icons.event_repeat_rounded,
              ),
              if (_kind == RecurrenceKind.everyNDays)
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: _intervalDays.toDouble().clamp(2, 30),
                        min: 2,
                        max: 30,
                        divisions: 28,
                        label: '$_intervalDays',
                        onChanged: (v) =>
                            setState(() => _intervalDays = v.round()),
                      ),
                    ),
                    Text('كل $_intervalDays يوم'),
                  ],
                ),
              _kindTile('شهري', RecurrenceKind.monthly, Icons.calendar_month),
              if (_kind == RecurrenceKind.monthly)
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: _dayOfMonth.toDouble().clamp(1, 31),
                        min: 1,
                        max: 31,
                        divisions: 30,
                        label: '$_dayOfMonth',
                        onChanged: (v) =>
                            setState(() => _dayOfMonth = v.round()),
                      ),
                    ),
                    Text('يوم $_dayOfMonth'),
                  ],
                ),
              if (_kind == RecurrenceKind.monthly)
                Text(
                  'الشهور الأقصر بتنزل لآخر يوم فيها.',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
              _kindTile(
                'كل عدد شهور',
                RecurrenceKind.everyNMonths,
                Icons.calendar_view_month_rounded,
              ),
              if (_kind == RecurrenceKind.everyNMonths)
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: _intervalMonths.toDouble().clamp(2, 12),
                        min: 2,
                        max: 12,
                        divisions: 10,
                        label: '$_intervalMonths',
                        onChanged: (v) =>
                            setState(() => _intervalMonths = v.round()),
                      ),
                    ),
                    Text(RecurrenceService.label(
                      RecurrenceRule.everyNMonths(_intervalMonths),
                    )),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: canSave
              ? () => Navigator.of(context).pop(MilestoneRecurrenceChoice(rule))
              : null,
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
