import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import '../widgets/desktop/desktop_grid.dart';
import '../services/goal_deadline.dart';
import '../services/google_calendar_sync_service.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import '../widgets/milestone_priority.dart';
import '../widgets/milestone_recurrence.dart';

class GoalsScreen extends StatelessWidget {
  final List<Goal> goals;
  final List<JournalEntry> entries;

  /// Pomodoro/Focus sessions, used so a goal worked on through the timer is
  /// not reported as stale just because no journal entry was written.
  final List<PomodoroSession> pomodoroSessions;
  final void Function(Goal goal) onSaveGoal;
  final ValueChanged<String> onDeleteGoal;
  final void Function(String goalId, String milestoneId, bool done)
  onToggleMilestone;
  final ValueChanged<String> onAddHour;
  final ValueChanged<Goal> onFocusGoal;
  final void Function(String goalId, int oldIndex, int newIndex)
  onReorderMilestones;

  /// Sets or clears one subtask's priority. Optional so a host that only reads
  /// goals can leave the chip read-only.
  final void Function(String goalId, String milestoneId, int? priority)?
  onSetMilestonePriority;

  /// Opens the natural-language quick add (#104). Optional: a host that cannot
  /// create subtasks simply does not show the button.
  final VoidCallback? onOpenQuickAdd;

  /// Sets or clears one subtask's repeat rule (#102). Optional so a host that
  /// only reads goals can leave the chip read-only.
  final void Function(String goalId, String milestoneId, RecurrenceRule? rule)?
  onSetMilestoneRecurrence;

  const GoalsScreen({
    super.key,
    required this.goals,
    this.entries = const [],
    this.pomodoroSessions = const [],
    required this.onSaveGoal,
    required this.onDeleteGoal,
    required this.onToggleMilestone,
    required this.onAddHour,
    required this.onFocusGoal,
    required this.onReorderMilestones,
    this.onSetMilestonePriority,
    this.onSetMilestoneRecurrence,
    this.onOpenQuickAdd,
  });

  void _openGoalDialog(BuildContext context, {Goal? existing}) {
    showDialog<void>(
      context: context,
      builder: (_) => _GoalEditorDialog(
        existing: existing,
        onSaveGoal: onSaveGoal,
      ),
    );
  }

  /// Hours logged for [goal] in the last 14 days. Used for the forecast.
  ///
  /// Pomodoro/Focus sessions count as well: finishing a session on a goal adds
  /// minutes to that goal without creating a journal entry, so counting only
  /// [entries] used to flag actively worked goals as stale.
  double _weeklyPace(Goal goal) {
    final cutoff = DateTime.now().subtract(const Duration(days: 14));
    final goalId = goal.id;
    int minutes = 0;
    for (final e in entries) {
      if (e.goalId != goalId) continue;
      final dt = DateTime.tryParse(e.date);
      if (dt != null && !dt.isBefore(cutoff)) minutes += 60;
    }
    for (final p in pomodoroSessions) {
      // A cancelled row credited no goal, so it cannot add to its breakdown.
      if (!p.countsAsSession) continue;
      if (p.goalId != goalId) continue;
      final started = DateTime.fromMillisecondsSinceEpoch(p.startedAt);
      if (!started.isBefore(cutoff)) minutes += p.durationMinutes;
    }
    return minutes / 60.0 / 2.0; // hours per week
  }

  /// True when [goal] itself records work in the last [days] days.
  bool _workedWithin(Goal goal, int days) {
    final raw = goal.lastWorkedDate;
    if (raw == null || raw.isEmpty) return false;
    final dt = DateTime.tryParse(raw);
    if (dt == null) return false;
    return !dt.isBefore(DateTime.now().subtract(Duration(days: days)));
  }

  String _dateLabel(DateTime d) => formatDateKey(d);

  Widget _forecastLine(BuildContext context, Goal g) {
    final cs = Theme.of(context).colorScheme;
    if (g.targetHours > 0 && g.progressPercent >= 100) {
      return Text(
        '🎉 اكتمل الهدف',
        style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600),
      );
    }
    final now = DateTime.now();
    final remaining = (g.targetHours - g.loggedHours).clamp(0, 100000);
    final pace = _weeklyPace(g);
    // A deadline is a calendar date, so it is parsed as one: `DateTime.parse`
    // would put it at midnight and make "due today" read as already late (#99).
    final deadline = deadlineDate(g.deadline);

    String forecastText;
    Color color = cs.onSurfaceVariant;
    if (remaining == 0) {
      forecastText = 'لا تحتاج ساعات إضافية لهذا الهدف.';
    } else if (pace <= 0) {
      // Only claim the goal is stale when the goal itself has no work either.
      if (_workedWithin(g, 14)) {
        forecastText =
            'سجّلت تقدّماً على هذا الهدف مؤخراً — أضف ساعات جديدة لتحديث التوقع.';
      } else {
        forecastText = 'لم تسجّل ساعات لهذا الهدف في آخر أسبوعين.';
        color = const Color(0xFFB45309);
      }
    } else {
      final days = (remaining / (pace / 7.0)).ceil();
      final forecastDate = now.add(Duration(days: days));
      forecastText =
          'بالمعدل الحالي (${pace.toStringAsFixed(1)} س/أسبوع) '
          'ستكمله في ${_dateLabel(forecastDate)}';
      if (deadline != null && dayStart(forecastDate).isAfter(deadline)) {
        color = cs.error;
        forecastText += ' — متأخر عن الموعد النهائي';
      }
    }
    // Due today is due, not overdue: the date is passed only once the day is.
    final deadlinePassed =
        g.progressPercent < 100 && isDeadlinePassed(g.deadline, now: now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(forecastText, style: TextStyle(fontSize: 12, color: color)),
        if (deadline != null)
          Text(
            deadlinePassed
                ? 'انتهى الموعد النهائي: ${g.deadline}'
                : 'الموعد النهائي: ${g.deadline}',
            style: TextStyle(
              fontSize: 12,
              color: deadlinePassed ? cs.error : cs.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = SaatyPaletteScope.maybeMetricsOf(context);
    if (desktop != null) return _buildDesktop(context);
    return Scaffold(
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (onOpenQuickAdd != null) ...[
            FloatingActionButton.small(
              heroTag: 'quick-add',
              tooltip: 'إضافة سريعة',
              onPressed: onOpenQuickAdd,
              child: const Icon(Icons.bolt_rounded),
            ),
            const SizedBox(height: 10),
          ],
          FloatingActionButton.extended(
            onPressed: () => _openGoalDialog(context),
            icon: const Icon(Icons.add),
            label: const Text('هدف جديد'),
          ),
        ],
      ),
      body: goals.isEmpty
          ? const Center(child: Text('أضف أول هدف لك للبدء 🎯'))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
              itemCount: goals.length,
              itemBuilder: (context, index) => Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: _goalBody(context, goals[index]),
                ),
              ),
            ),
    );
  }

  /// The desktop goals screen: the shell hosts it, so it draws no Scaffold and
  /// no AppBar of its own. The title line carries the create action, and the
  /// goals sit two to a grid row, each card as tall as its own milestones.
  Widget _buildDesktop(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopScreenHeader(
            title: 'الأهداف',
            subtitle: goals.isEmpty
                ? null
                : '${goals.length} هدف • ${formatDurationMinutesArabic(_totalMinutes())} مسجّلة',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onOpenQuickAdd != null) ...[
                  OutlinedButton.icon(
                    onPressed: onOpenQuickAdd,
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('إضافة سريعة'),
                  ),
                  const SizedBox(width: 8),
                ],
                FilledButton.icon(
                  onPressed: () => _openGoalDialog(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('هدف جديد'),
                ),
              ],
            ),
          ),
          const SizedBox(height: SaatyMetrics.gridGutter),
          if (goals.isEmpty)
            DesktopCard(
              child: Text(
                'أضف أول هدف لك للبدء 🎯',
                style: SaatyType.bodyStyle(palette.inkSecondary),
              ),
            )
          else
            DesktopGridFlow(
              span: 6,
              children: [
                for (final g in goals)
                  DesktopCard(child: _goalBody(context, g)),
              ],
            ),
        ],
      ),
    );
  }

  int _totalMinutes() =>
      goals.fold<int>(0, (sum, g) => sum + g.totalLoggedMinutes);

  /// Everything inside one goal card, shared by the mobile list and the desktop
  /// grid so the two compositions never drift apart.
  Widget _goalBody(BuildContext context, Goal g) {
    final cs = Theme.of(context).colorScheme;
    return Column(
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
              onPressed: () =>
                  GoogleCalendarSyncService.openGoalInGoogleCalendar(g),
              icon: const Icon(Icons.calendar_month_outlined, size: 20),
            ),
            IconButton(
              onPressed: () => _openGoalDialog(context, existing: g),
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
              '${g.category} • ${formatDurationMinutesArabic(g.totalLoggedMinutes)} / ${g.targetHours} ساعة',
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
        const SizedBox(height: 8),
        _forecastLine(context, g),
        if (g.milestones.isNotEmpty) ...[
          const SizedBox(height: 8),
          // Long-press a subtask to drag it into a new order.
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: g.milestones.length,
            onReorder: (oldIndex, newIndex) {
              HapticService.tap();
              onReorderMilestones(g.id, oldIndex, newIndex);
            },
            itemBuilder: (context, i) {
              final m = g.milestones[i];
              return ReorderableDelayedDragStartListener(
                key: ValueKey('${g.id}_${m.id}'),
                index: i,
                child: CheckboxListTile(
                  value: m.done,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    m.text,
                    style: TextStyle(
                      decoration: m.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  secondary: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // The rank rides on the row itself: one tap opens the
                      // five options, and picking one is the write. The list
                      // keeps the user's manual order here; only the timer's
                      // picker sorts by priority (#100).
                      MilestonePriorityChip(
                        priority: m.priority,
                        onChanged: onSetMilestonePriority == null
                            ? null
                            : (picked) => onSetMilestonePriority!(
                                g.id,
                                m.id,
                                picked,
                              ),
                      ),
                      const SizedBox(width: 4),
                      // The repeat rule rides on the row too: a tap opens the
                      // picker, and saving is the write (#102).
                      MilestoneRecurrenceChip(
                        recurrence: m.recurrence,
                        onChanged: onSetMilestoneRecurrence == null
                            ? null
                            : (picked) => onSetMilestoneRecurrence!(
                                g.id,
                                m.id,
                                picked,
                              ),
                      ),
                      if (m.spentMinutes > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: cs.primaryContainer.withOpacity(0.6),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '⏱ ${formatDurationMinutesArabic(m.spentMinutes)}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: cs.onPrimaryContainer,
                            ),
                          ),
                        ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.drag_indicator_rounded,
                        size: 18,
                        color: cs.outline,
                      ),
                    ],
                  ),
                  onChanged: (v) {
                    if (v == true) {
                      HapticService.success();
                      SoundService.milestoneDone();
                    } else {
                      HapticService.tap();
                    }
                    onToggleMilestone(g.id, m.id, v ?? false);
                  },
                ),
              );
            },
          ),
        ],
        const SizedBox(height: 8),
        // Wraps instead of a Row: a card on the grid is narrower than the
        // phone's full width, and the two actions must not overflow it.
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: () {
                HapticService.medium();
                onFocusGoal(g);
              },
              icon: const Icon(Icons.play_arrow, size: 18),
              label: const Text('ابدأ العمل عليه'),
            ),
            OutlinedButton(
              onPressed: () {
                HapticService.tap();
                onAddHour(g.id);
              },
              child: const Text('+1 ساعة'),
            ),
          ],
        ),
      ],
    );
  }
}

class _GoalEditorDialog extends StatefulWidget {
  const _GoalEditorDialog({
    required this.existing,
    required this.onSaveGoal,
  });

  final Goal? existing;
  final ValueChanged<Goal> onSaveGoal;

  @override
  State<_GoalEditorDialog> createState() => _GoalEditorDialogState();
}

class _GoalEditorDialogState extends State<_GoalEditorDialog> {
  late final String _goalId;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _hoursCtrl;
  final TextEditingController _newSubtaskCtrl = TextEditingController();
  final FocusNode _newSubtaskFocus = FocusNode();
  late final List<GoalMilestone> _editableMilestones;
  late final List<GlobalKey> _milestoneKeys;
  late String _category;
  String? _deadline;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _goalId = existing?.id ?? 'g_${DateTime.now().millisecondsSinceEpoch}';
    _titleCtrl = TextEditingController(text: existing?.title ?? '');
    _hoursCtrl = TextEditingController(
      text: (existing?.targetHours ?? 10).toString(),
    );
    _category = existing?.category ?? 'عمل';
    _deadline = existing?.deadline;
    _editableMilestones = <GoalMilestone>[...(existing?.milestones ?? [])];
    _milestoneKeys = List<GlobalKey>.generate(
      _editableMilestones.length,
      (_) => GlobalKey(),
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _hoursCtrl.dispose();
    _newSubtaskCtrl.dispose();
    _newSubtaskFocus.dispose();
    super.dispose();
  }

  void _addSubtask() {
    final text = _newSubtaskCtrl.text.trim();
    if (text.isEmpty) {
      _newSubtaskFocus.requestFocus();
      return;
    }
    HapticService.tap();
    setState(() {
      _editableMilestones.add(
        GoalMilestone(
          id: 'm_${DateTime.now().millisecondsSinceEpoch}_${_editableMilestones.length}',
          goalId: _goalId,
          text: text,
        ),
      );
      _milestoneKeys.add(GlobalKey());
      _newSubtaskCtrl.clear();
    });
    _newSubtaskFocus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final key = _milestoneKeys.lastOrNull;
      if (key?.currentContext == null) return;
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 180),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  Future<void> _editSubtask(int index) async {
    final ms = _editableMilestones[index];
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => _EditSubtaskDialog(initialText: ms.text),
    );
    if (updated != null && updated.isNotEmpty && mounted) {
      setState(() {
        _editableMilestones[index] = ms.copyWith(text: updated);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final existing = widget.existing;
    return AlertDialog(
      title: Text(existing != null ? 'تعديل الهدف' : 'هدف جديد'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'عنوان الهدف',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(
                  labelText: 'التصنيف',
                  border: OutlineInputBorder(),
                ),
                items: const ['عمل', 'دراسة', 'شخصي', 'صحة']
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _hoursCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'الساعات المستهدفة',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  HapticService.tap();
                  final initial =
                      (_deadline != null
                          ? DateTime.tryParse(_deadline!)
                          : null) ??
                      DateTime.now().add(const Duration(days: 7));
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: initial,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                    helpText: 'اختر الموعد النهائي (اختياري)',
                    cancelText: 'إلغاء',
                    confirmText: 'اختيار',
                  );
                  if (picked != null && mounted) {
                    setState(() => _deadline = formatDateKey(picked));
                  }
                },
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'الموعد النهائي (اختياري)',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.event_outlined),
                    suffixIcon: _deadline != null
                        ? IconButton(
                            tooltip: 'إزالة الموعد النهائي',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              HapticService.tap();
                              setState(() => _deadline = null);
                            },
                          )
                        : null,
                  ),
                  child: Text(
                    _deadline ?? 'بدون موعد نهائي',
                    style: TextStyle(
                      color: _deadline != null
                          ? cs.onSurface
                          : cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.checklist_rounded, size: 18, color: cs.primary),
                  const SizedBox(width: 6),
                  const Text(
                    'الخطوات الفرعية (Subtasks)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const Spacer(),
                  if (_editableMilestones.isNotEmpty)
                    Text(
                      '${_editableMilestones.length}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: cs.primary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newSubtaskCtrl,
                      focusNode: _newSubtaskFocus,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addSubtask(),
                      decoration: const InputDecoration(
                        hintText: 'أضف خطوة فرعية...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'إضافة خطوة',
                    onPressed: _addSubtask,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (_editableMilestones.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      for (int i = 0; i < _editableMilestones.length; i++)
                        Container(
                          key: _milestoneKeys[i],
                          decoration: i < _editableMilestones.length - 1
                              ? BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: cs.outlineVariant.withValues(
                                        alpha: 0.5,
                                      ),
                                    ),
                                  ),
                                )
                              : null,
                          child: ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 0,
                            ),
                            leading: Icon(
                              _editableMilestones[i].done
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked,
                              size: 18,
                              color: _editableMilestones[i].done
                                  ? cs.primary
                                  : cs.outline,
                            ),
                            title: Text(
                              _editableMilestones[i].text,
                              style: TextStyle(
                                fontSize: 13,
                                decoration: _editableMilestones[i].done
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            subtitle: _editableMilestones[i].spentMinutes > 0
                                ? Text(
                                    '⏱ ${formatDurationMinutesArabic(_editableMilestones[i].spentMinutes)}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: cs.primary,
                                    ),
                                  )
                                : null,
                            onTap: () => _editSubtask(i),
                            trailing: IconButton(
                              tooltip: 'حذف الخطوة',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                HapticService.tap();
                                setState(() {
                                  _editableMilestones.removeAt(i);
                                  _milestoneKeys.removeAt(i);
                                });
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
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
          onPressed: () {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) return;
            final pendingSub = _newSubtaskCtrl.text.trim();
            if (pendingSub.isNotEmpty) {
              _editableMilestones.add(
                GoalMilestone(
                  id: 'm_${DateTime.now().millisecondsSinceEpoch}_${_editableMilestones.length}',
                  goalId: _goalId,
                  text: pendingSub,
                ),
              );
            }
            final targetH = int.tryParse(_hoursCtrl.text.trim()) ?? 10;
            final goal = Goal(
              id: _goalId,
              title: title,
              category: _category,
              targetHours: targetH.clamp(1, 500),
              loggedHours: existing?.loggedHours ?? 0,
              loggedMinutes: existing?.totalLoggedMinutes ?? 0,
              deadline: _deadline,
              lastWorkedDate: existing?.lastWorkedDate,
              milestones: _editableMilestones,
            );
            widget.onSaveGoal(goal);
            Navigator.of(context).pop();
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class _EditSubtaskDialog extends StatefulWidget {
  const _EditSubtaskDialog({required this.initialText});

  final String initialText;

  @override
  State<_EditSubtaskDialog> createState() => _EditSubtaskDialogState();
}

class _EditSubtaskDialogState extends State<_EditSubtaskDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تعديل الخطوة الفرعية'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'عنوان الخطوة',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
