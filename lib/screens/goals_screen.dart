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
    final goalId = existing?.id ?? 'g_${DateTime.now().millisecondsSinceEpoch}';
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final hoursCtrl = TextEditingController(
      text: (existing?.targetHours ?? 10).toString(),
    );
    final newSubtaskCtrl = TextEditingController();
    // Enter adds the subtask and hands the same field straight back, so a list
    // of five steps is five typed lines rather than five clicks.
    final newSubtaskFocus = FocusNode();
    final milestoneKeys = <GlobalKey>[];
    String category = existing?.category ?? 'عمل';
    String? deadline = existing?.deadline;
    final editableMilestones = <GoalMilestone>[...(existing?.milestones ?? [])];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          void addSubtask() {
            final text = newSubtaskCtrl.text.trim();
            if (text.isEmpty) {
              // A rejected add must not steal the keyboard: the user is still
              // typing, they just have not typed anything yet.
              newSubtaskFocus.requestFocus();
              return;
            }
            HapticService.tap();
            setDlgState(() {
              editableMilestones.add(
                GoalMilestone(
                  id: 'm_${DateTime.now().millisecondsSinceEpoch}_${editableMilestones.length}',
                  goalId: goalId,
                  text: text,
                ),
              );
              milestoneKeys.add(GlobalKey());
              newSubtaskCtrl.clear();
            });
            newSubtaskFocus.requestFocus();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final key = milestoneKeys.lastOrNull;
              if (key?.currentContext == null) return;
              Scrollable.ensureVisible(
                key!.currentContext!,
                duration: const Duration(milliseconds: 180),
                alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
              );
            });
          }

          Future<void> editSubtask(int index) async {
            final ms = editableMilestones[index];
            final editCtrl = TextEditingController(text: ms.text);
            final updated = await showDialog<String>(
              context: ctx,
              builder: (eCtx) => AlertDialog(
                title: const Text('تعديل الخطوة الفرعية'),
                content: TextField(
                  controller: editCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'عنوان الخطوة',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (v) => Navigator.of(eCtx).pop(v.trim()),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(eCtx).pop(),
                    child: const Text('إلغاء'),
                  ),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(eCtx).pop(editCtrl.text.trim()),
                    child: const Text('حفظ'),
                  ),
                ],
              ),
            );
            if (updated != null && updated.isNotEmpty) {
              setDlgState(() {
                editableMilestones[index] = ms.copyWith(text: updated);
              });
            }
          }

          final cs = Theme.of(ctx).colorScheme;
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
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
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
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        HapticService.tap();
                        final initial =
                            (deadline != null
                                ? DateTime.tryParse(deadline!)
                                : null) ??
                            DateTime.now().add(const Duration(days: 7));
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: initial,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                          helpText: 'اختر الموعد النهائي (اختياري)',
                          cancelText: 'إلغاء',
                          confirmText: 'اختيار',
                        );
                        if (picked != null) {
                          setDlgState(() => deadline = formatDateKey(picked));
                        }
                      },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'الموعد النهائي (اختياري)',
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.event_outlined),
                          suffixIcon: deadline != null
                              ? IconButton(
                                  tooltip: 'إزالة الموعد النهائي',
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () {
                                    HapticService.tap();
                                    setDlgState(() => deadline = null);
                                  },
                                )
                              : null,
                        ),
                        child: Text(
                          deadline ?? 'بدون موعد نهائي',
                          style: TextStyle(
                            color: deadline != null
                                ? cs.onSurface
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(
                          Icons.checklist_rounded,
                          size: 18,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'الخطوات الفرعية (Subtasks)',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const Spacer(),
                        if (editableMilestones.isNotEmpty)
                          Text(
                            '${editableMilestones.length}',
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
                            controller: newSubtaskCtrl,
                            focusNode: newSubtaskFocus,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => addSubtask(),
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
                          onPressed: addSubtask,
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                    if (editableMilestones.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withOpacity(0.4),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: cs.outlineVariant),
                        ),
                        child: Column(
                          children: [
                            for (int i = 0; i < editableMilestones.length; i++)
                              Container(
                                decoration: i < editableMilestones.length - 1
                                    ? BoxDecoration(
                                        border: Border(
                                          bottom: BorderSide(
                                            color: cs.outlineVariant
                                                .withOpacity(0.5),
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
                                    editableMilestones[i].done
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked,
                                    size: 18,
                                    color: editableMilestones[i].done
                                        ? cs.primary
                                        : cs.outline,
                                  ),
                                  title: Text(
                                    editableMilestones[i].text,
                                    style: TextStyle(
                                      fontSize: 13,
                                      decoration: editableMilestones[i].done
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  subtitle:
                                      editableMilestones[i].spentMinutes > 0
                                      ? Text(
                                          '⏱ ${formatDurationMinutesArabic(editableMilestones[i].spentMinutes)}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: cs.primary,
                                          ),
                                        )
                                      : null,
                                  onTap: () => editSubtask(i),
                                  trailing: IconButton(
                                    tooltip: 'حذف الخطوة',
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      HapticService.tap();
                                      setDlgState(
                                        () => editableMilestones.removeAt(i),
                                      );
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
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  final title = titleCtrl.text.trim();
                  if (title.isEmpty) return;
                  // Auto-add pending text in the subtask input if user typed one
                  final pendingSub = newSubtaskCtrl.text.trim();
                  if (pendingSub.isNotEmpty) {
                    editableMilestones.add(
                      GoalMilestone(
                        id: 'm_${DateTime.now().millisecondsSinceEpoch}_${editableMilestones.length}',
                        goalId: goalId,
                        text: pendingSub,
                      ),
                    );
                  }
                  final targetH = int.tryParse(hoursCtrl.text.trim()) ?? 10;
                  final goal = Goal(
                    id: goalId,
                    title: title,
                    category: category,
                    targetHours: targetH.clamp(1, 500),
                    loggedHours: existing?.loggedHours ?? 0,
                    loggedMinutes: existing?.totalLoggedMinutes ?? 0,
                    deadline: deadline,
                    lastWorkedDate: existing?.lastWorkedDate,
                    milestones: editableMilestones,
                  );
                  onSaveGoal(goal);
                  Navigator.of(ctx).pop();
                },
                child: const Text('حفظ'),
              ),
            ],
          );
        },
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

  String _dateLabel(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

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
