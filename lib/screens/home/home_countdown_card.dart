import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../models/date_keys.dart';
import '../../widgets/adaptive_modal.dart';

/// Stores a countdown the user typed. False when the input is unusable.
typedef CountdownSaver = Future<bool> Function(
  Countdown? existing,
  String title,
  String date,
  String? emoji,
);

/// What the editor came back with: the fields, or a delete request.
class CountdownEdit {
  const CountdownEdit({
    required this.title,
    required this.date,
    this.emoji,
    this.delete = false,
  });

  final String title;
  final String date;
  final String? emoji;
  final bool delete;
}

/// The home screen's countdown card (#101).
///
/// It shows the nearest [visibleCount] dates and counts the rest instead of
/// growing into a second list screen. A date that has passed says how long ago
/// rather than disappearing: an exam that was yesterday is still the reason the
/// user opened the app.
class HomeCountdownCard extends StatelessWidget {
  const HomeCountdownCard({
    super.key,
    required this.countdowns,
    this.now,
    this.onAdd,
    this.onEdit,
    this.onDelete,
    this.visibleCount = 3,
  });

  final List<Countdown> countdowns;
  final DateTime? now;
  final VoidCallback? onAdd;
  final ValueChanged<Countdown>? onEdit;
  final ValueChanged<Countdown>? onDelete;
  final int visibleCount;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sorted = sortCountdownsForDisplay(countdowns, now: now);
    final shown = sorted.take(visibleCount).toList();
    final hidden = sorted.length - shown.length;

    return Container(
      key: const Key('home-countdown-card'),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.event_outlined, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text(
                'عداد تنازلي',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const Spacer(),
              if (onAdd != null)
                IconButton(
                  key: const Key('countdown-add'),
                  tooltip: 'ضيف تاريخ مهم',
                  visualDensity: VisualDensity.compact,
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 20),
                ),
            ],
          ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
              child: Text(
                'مفيش مناسبات متسجلة — ضيف تاريخ مهم',
                key: const Key('countdown-empty'),
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
            )
          else ...[
            for (final countdown in shown) _row(context, countdown),
            if (hidden > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                child: Text(
                  'و$hidden كمان',
                  key: const Key('countdown-more'),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, Countdown countdown) {
    final cs = Theme.of(context).colorScheme;
    final days = countdown.daysLeft(now: now);
    final past = days != null && days < 0;
    final wording = countdown.wording(now: now) ?? countdown.date;

    return InkWell(
      key: Key('countdown-row-${countdown.id}'),
      borderRadius: BorderRadius.circular(12),
      onTap: onEdit == null ? null : () => onEdit!(countdown),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            if (countdown.emoji != null && countdown.emoji!.isNotEmpty)
              Text(countdown.emoji!, style: const TextStyle(fontSize: 18))
            else
              Icon(Icons.event_outlined, size: 18, color: cs.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                countdown.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: cs.onSurface),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: past ? cs.surfaceContainerHighest : cs.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                wording,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: past ? cs.onSurfaceVariant : cs.onPrimaryContainer,
                ),
              ),
            ),
            if (onDelete != null)
              IconButton(
                key: Key('countdown-delete-${countdown.id}'),
                tooltip: 'احذف',
                visualDensity: VisualDensity.compact,
                onPressed: () => onDelete!(countdown),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Opens the add/edit sheet for a countdown. Returns null when it was
/// dismissed without a change.
Future<CountdownEdit?> showCountdownEditor(
  BuildContext context, {
  Countdown? existing,
  DateTime? now,
}) {
  return showAdaptiveModal<CountdownEdit>(
    context: context,
    desktopMaxWidth: SaatyDialogWidth.goalPicker,
    builder: (_) => _CountdownEditorSheet(existing: existing, now: now),
  );
}

class _CountdownEditorSheet extends StatefulWidget {
  const _CountdownEditorSheet({this.existing, this.now});

  final Countdown? existing;
  final DateTime? now;

  @override
  State<_CountdownEditorSheet> createState() => _CountdownEditorSheetState();
}

class _CountdownEditorSheetState extends State<_CountdownEditorSheet> {
  late final TextEditingController _title;
  late final TextEditingController _emoji;
  late String _date;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.existing?.title ?? '');
    _emoji = TextEditingController(text: widget.existing?.emoji ?? '');
    _date = widget.existing?.date ??
        dateKeyOfLocalDay(widget.now ?? DateTime.now());
  }

  @override
  void dispose() {
    _title.dispose();
    _emoji.dispose();
    super.dispose();
  }

  String get _dateLabel {
    final parsed = dateKeyToUtc(_date);
    if (parsed == null) return _date;
    final weekday = kArabicWeekdayNames[(parsed.weekday - 1).clamp(0, 6)];
    final month = kArabicMonthNames[(parsed.month - 1).clamp(0, 11)];
    return '$weekday ${parsed.day} $month ${parsed.year}';
  }

  Future<void> _pickDate() async {
    final initial = dateKeyToUtc(_date) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => _date = dateKeyOfLocalDay(picked));
  }

  void _submit() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    Navigator.of(context).pop(
      CountdownEdit(
        title: title,
        date: _date,
        emoji: _emoji.text.trim().isEmpty ? null : _emoji.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: 20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.existing == null ? 'تاريخ مهم جديد' : 'تعديل التاريخ',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('countdown-title-field'),
            controller: _title,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'الاسم',
              hintText: 'امتحان، تسليم، سفر…',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('countdown-date-button'),
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text(_dateLabel),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 76,
                child: TextField(
                  key: const Key('countdown-emoji-field'),
                  controller: _emoji,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(labelText: 'إيموجي'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (widget.existing != null)
                TextButton.icon(
                  key: const Key('countdown-editor-delete'),
                  onPressed: () => Navigator.of(context).pop(
                    const CountdownEdit(
                      title: '',
                      date: '',
                      delete: true,
                    ),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('احذف'),
                ),
              const Spacer(),
              FilledButton(
                key: const Key('countdown-save'),
                onPressed: _submit,
                child: const Text('حفظ'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
