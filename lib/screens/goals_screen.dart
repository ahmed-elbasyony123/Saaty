import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../models/review_schedule.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import '../widgets/desktop/desktop_grid.dart';
import '../services/goal_deadline.dart';
import '../services/google_calendar_sync_service.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import '../widgets/milestone_priority.dart';
import '../widgets/milestone_recurrence.dart';
import '../widgets/swipe_reveal_delete.dart';

class GoalsScreen extends StatefulWidget {
  final List<Goal> goals;
  final List<JournalEntry> entries;

  /// Pomodoro/Focus sessions, used so a goal worked on through the timer is
  /// not reported as stale just because no journal entry was written.
  final List<PomodoroSession> pomodoroSessions;
  final void Function(Goal goal) onSaveGoal;
  final ValueChanged<String> onDeleteGoal;
  final void Function(String goalId, String milestoneId, bool done)
  onToggleMilestone;
  final void Function(String goalId, String milestoneId)? onDeleteMilestone;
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
    this.onDeleteMilestone,
    required this.onToggleMilestone,
    required this.onAddHour,
    required this.onFocusGoal,
    required this.onReorderMilestones,
    this.onSetMilestonePriority,
    this.onSetMilestoneRecurrence,
    this.onOpenQuickAdd,
    this.reviewIntervals = const <int>[3, 7, 21],
  });

  /// The gaps a new goal starts its review schedule with (#175), from settings.
  final List<int> reviewIntervals;

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  final SwipeRevealController _swipeController = SwipeRevealController();
  String? _selectedProject;
  String? _selectedTag;
  bool _onlyNoProject = false;

  @override
  void dispose() {
    _swipeController.dispose();
    super.dispose();
  }

  List<Goal> get goals => widget.goals;
  List<JournalEntry> get entries => widget.entries;
  List<PomodoroSession> get pomodoroSessions => widget.pomodoroSessions;
  void Function(Goal goal) get onSaveGoal => widget.onSaveGoal;
  ValueChanged<String> get onDeleteGoal => widget.onDeleteGoal;
  void Function(String goalId, String milestoneId, bool done)
  get onToggleMilestone => widget.onToggleMilestone;
  ValueChanged<String> get onAddHour => widget.onAddHour;
  ValueChanged<Goal> get onFocusGoal => widget.onFocusGoal;
  void Function(String goalId, int oldIndex, int newIndex)
  get onReorderMilestones => widget.onReorderMilestones;
  void Function(String goalId, String milestoneId, int? priority)?
  get onSetMilestonePriority => widget.onSetMilestonePriority;
  VoidCallback? get onOpenQuickAdd => widget.onOpenQuickAdd;
  void Function(String goalId, String milestoneId, RecurrenceRule? rule)?
  get onSetMilestoneRecurrence => widget.onSetMilestoneRecurrence;

  List<String> get _allProjects {
    final set = <String>{};
    for (final g in goals) {
      if (g.project != null && g.project!.isNotEmpty) set.add(g.project!);
    }
    return set.toList()..sort();
  }

  List<String> get _allTags {
    final set = <String>{};
    for (final g in goals) {
      set.addAll(g.tags);
    }
    return set.toList()..sort();
  }

  List<Goal> get _filteredGoals => goals.where((g) {
        if (_onlyNoProject && g.project != null) return false;
        if (_selectedProject != null && g.project != _selectedProject) {
          return false;
        }
        if (_selectedTag != null && !g.tags.contains(_selectedTag)) {
          return false;
        }
        return true;
      }).toList();

  Widget _buildFilterStrip(BuildContext context) {
    final projects = _allProjects;
    final tags = _allTags;
    if (projects.isEmpty && tags.isEmpty) return const SizedBox.shrink();
    final hasUnassigned = goals.any((g) => g.project == null);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (projects.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('الكل'),
                    selected: _selectedProject == null && !_onlyNoProject,
                    onSelected: (_) => setState(() {
                      _selectedProject = null;
                      _onlyNoProject = false;
                    }),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 6),
                  for (final proj in projects) ...[
                    ChoiceChip(
                      avatar: const Icon(Icons.folder_outlined, size: 16),
                      label: Text(proj),
                      selected: _selectedProject == proj,
                      onSelected: (_) => setState(() {
                        _selectedProject =
                            _selectedProject == proj ? null : proj;
                        _onlyNoProject = false;
                      }),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (hasUnassigned)
                    ChoiceChip(
                      label: const Text('بدون مشروع'),
                      selected: _onlyNoProject,
                      onSelected: (_) => setState(() {
                        _onlyNoProject = !_onlyNoProject;
                        _selectedProject = null;
                      }),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
          if (tags.isNotEmpty) ...[
            if (projects.isNotEmpty) const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final tag in tags) ...[
                    FilterChip(
                      label: Text('#$tag'),
                      selected: _selectedTag == tag,
                      onSelected: (_) => setState(() {
                        _selectedTag = _selectedTag == tag ? null : tag;
                      }),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _openGoalDialog(BuildContext context, {Goal? existing}) {
    showDialog<void>(
      context: context,
      builder: (_) => _GoalEditorDialog(
        existing: existing,
        existingProjects: _allProjects,
        existingTags: _allTags,
        reviewIntervals: widget.reviewIntervals,
        onSaveGoal: onSaveGoal,
      ),
    );
  }

  /// Hours logged for [goal] in the last 14 days. Used for the forecast.
  ///
  /// Pomodoro/Focus sessions count as well: finishing a session on a goal adds
  /// minutes to that goal without creating a journal entry, so counting only
  /// The lectures whose spaced repetition has come round (#175).
  ///
  /// One card per due goal, above the list, with the one action that matters:
  /// the review was done. Completing it moves the goal to its next gap, so the
  /// card disappears until that gap is up.
  Widget _buildReviewStrip(BuildContext context) {
    final due = goalsDueForReview(goals, DateTime.now());
    if (due.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'مراجعة مستحقة اليوم',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          for (final goal in due)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          goal.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _reviewSubtitle(goal),
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        widget.onSaveGoal(advanceReview(goal, DateTime.now())),
                    child: const Text('تمت المراجعة'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _reviewSubtitle(Goal goal) {
    final schedule = goal.reviewSchedule;
    final overdue = schedule.daysOverdue(DateTime.now());
    final round = schedule.stage + 1;
    final total = schedule.intervals.length;
    // Numbers travel with their unit so a launcher or a line break cannot
    // split them (#170); the round is written as 2/3 for the same reason.
    final base = 'المراجعة $round/$total';
    return overdue > 0
        ? '$base • متأخرة ${countWithUnit(overdue, 'يوم')}'
        : base;
  }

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
          'بالمعدل الحالي (${pace.toStringAsFixed(1)} س/أسبوع) '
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
    if (desktop != null) {
      return SwipeRevealScope(
        controller: _swipeController,
        child: _buildDesktop(context),
      );
    }
    return SwipeRevealScope(
      controller: _swipeController,
      child: Scaffold(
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
            : Builder(
                builder: (context) {
                  final visible = _filteredGoals;
                  final showGrouped = _selectedProject == null &&
                      !_onlyNoProject &&
                      _allProjects.isNotEmpty;
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
                    children: [
                      _buildReviewStrip(context),
                      _buildFilterStrip(context),
                      if (visible.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: Text('لا توجد أهداف مطابقة لهذا الفلتر.'),
                          ),
                        )
                      else if (showGrouped)
                        ..._buildGroupedMobile(context, visible)
                      else
                        for (final g in visible) _mobileGoalCard(context, g),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _mobileGoalCard(BuildContext context, Goal g) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SwipeRevealDelete(
          itemId: 'goal_${g.id}',
          borderRadius: BorderRadius.circular(20),
          deleteButtonKey: Key('goal_swipe_delete_${g.id}'),
          onDelete: () => onDeleteGoal(g.id),
          child: Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _goalBody(context, g),
            ),
          ),
        ),
      );

  Widget _desktopGoalCard(BuildContext context, Goal g) => SwipeRevealDelete(
        itemId: 'goal_${g.id}',
        borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
        deleteButtonKey: Key('goal_swipe_delete_${g.id}'),
        onDelete: () => onDeleteGoal(g.id),
        child: DesktopCard(child: _goalBody(context, g)),
      );

  List<Widget> _buildGroupedMobile(BuildContext context, List<Goal> list) {
    final grouped = <String?, List<Goal>>{};
    for (final g in list) {
      grouped.putIfAbsent(g.project, () => []).add(g);
    }
    final keys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == null) return 1;
        if (b == null) return -1;
        return a.compareTo(b);
      });
    final widgets = <Widget>[];
    for (final key in keys) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
          child: Row(
            children: [
              Icon(
                key == null
                    ? Icons.inbox_outlined
                    : Icons.folder_outlined,
                size: 17,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                key ?? 'أهداف عامة',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      );
      for (final g in grouped[key]!) {
        widgets.add(_mobileGoalCard(context, g));
      }
    }
    return widgets;
  }

  /// The desktop goals screen: the shell hosts it, so it draws no Scaffold and
  /// no AppBar of its own. The title line carries the create action, and the
  /// goals sit two to a grid row, each card as tall as its own milestones.
  Widget _buildDesktop(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    final visible = _filteredGoals;
    final showGrouped = _selectedProject == null &&
        !_onlyNoProject &&
        _allProjects.isNotEmpty;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopScreenHeader(
            title: 'الأهداف',
            subtitle: goals.isEmpty
                ? null
                : '${goals.length} هدف • ${formatDurationMinutesArabic(_totalMinutes())} مسجّلة',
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
          if (goals.isNotEmpty) _buildFilterStrip(context),
          if (goals.isEmpty)
            DesktopCard(
              child: Text(
                'أضف أول هدف لك للبدء 🎯',
                style: SaatyType.bodyStyle(palette.inkSecondary),
              ),
            )
          else if (visible.isEmpty)
            DesktopCard(
              child: Text(
                'لا توجد أهداف مطابقة لهذا الفلتر.',
                style: SaatyType.bodyStyle(palette.inkSecondary),
              ),
            )
          else if (showGrouped)
            ..._buildGroupedDesktop(context, visible)
          else
            DesktopGridFlow(
              span: 6,
              children: [
                for (final g in visible) _desktopGoalCard(context, g),
              ],
            ),
        ],
      ),
    );
  }

  List<Widget> _buildGroupedDesktop(BuildContext context, List<Goal> list) {
    final grouped = <String?, List<Goal>>{};
    for (final g in list) {
      grouped.putIfAbsent(g.project, () => []).add(g);
    }
    final keys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == null) return 1;
        if (b == null) return -1;
        return a.compareTo(b);
      });
    final widgets = <Widget>[];
    for (final key in keys) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 10),
          child: Row(
            children: [
              Icon(
                key == null ? Icons.inbox_outlined : Icons.folder_outlined,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                key ?? 'أهداف عامة',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      );
      widgets.add(
        DesktopGridFlow(
          span: 6,
          children: [
            for (final g in grouped[key]!) _desktopGoalCard(context, g),
          ],
        ),
      );
    }
    return widgets;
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
              '${g.category} • ${formatDurationMinutesArabic(g.totalLoggedMinutes)} / ${g.targetHours} ساعة',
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
        if (g.project != null || g.tags.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (g.project != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.folder_outlined,
                        size: 13,
                        color: cs.onPrimaryContainer,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        g.project!,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              for (final tag in g.tags)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '#$tag',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ],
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
                child: SwipeRevealDelete(
                  itemId: 'ms_${g.id}_${m.id}',
                  enabled: widget.onDeleteMilestone != null,
                  actionWidth: 76,
                  borderRadius: BorderRadius.circular(10),
                  deleteButtonKey: Key('milestone_swipe_delete_${g.id}_${m.id}'),
                  onDelete: () =>
                      widget.onDeleteMilestone?.call(g.id, m.id),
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
                              color: cs.primaryContainer.withValues(alpha: 0.6),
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
    this.existingProjects = const [],
    this.existingTags = const [],
    this.reviewIntervals = const <int>[3, 7, 21],
    required this.onSaveGoal,
  });

  final Goal? existing;
  final List<String> existingProjects;
  final List<String> existingTags;
  final List<int> reviewIntervals;
  final ValueChanged<Goal> onSaveGoal;

  @override
  State<_GoalEditorDialog> createState() => _GoalEditorDialogState();
}

class _GoalEditorDialogState extends State<_GoalEditorDialog> {
  late final String _goalId;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _hoursCtrl;
  late final TextEditingController _projectCtrl;
  final TextEditingController _newTagCtrl = TextEditingController();
  final TextEditingController _newSubtaskCtrl = TextEditingController();
  final FocusNode _newSubtaskFocus = FocusNode();
  late final List<GoalMilestone> _editableMilestones;
  late final List<GlobalKey> _milestoneKeys;
  late final List<String> _tags;
  late String _category;
  String? _deadline;

  /// Whether this goal takes part in spaced repetition (#175). A goal that
  /// does not is simply a goal: it never enters the review strip and nothing
  /// counts it.
  late bool _reviewEnabled;

  /// This goal's own gaps (#175), prefilled from the app default. A goal that
  /// keeps the default still stores what was on screen when it was saved, so
  /// changing the setting later does not silently reschedule goals that were
  /// created before the change.
  late final TextEditingController _intervalsCtrl;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _goalId = existing?.id ?? 'g_${DateTime.now().millisecondsSinceEpoch}';
    // New goals start scheduled, so the feature is visible without hunting for
    // it; a goal created as a plain goal can be switched off right here.
    _reviewEnabled = existing?.hasReviewSchedule ?? true;
    final startingIntervals = (existing != null &&
            existing.reviewIntervals.isNotEmpty)
        ? existing.reviewIntervals
        : widget.reviewIntervals;
    _intervalsCtrl = TextEditingController(
      text: startingIntervals.join(' / '),
    );
    _titleCtrl = TextEditingController(text: existing?.title ?? '');
    _hoursCtrl = TextEditingController(
      text: (existing?.targetHours ?? 10).toString(),
    );
    _projectCtrl = TextEditingController(text: existing?.project ?? '');
    _tags = <String>[...(existing?.tags ?? const [])];
    _category = existing?.category ?? 'عمل';
    _deadline = existing?.deadline;
    _editableMilestones = <GoalMilestone>[...(existing?.milestones ?? [])];
    _milestoneKeys = List<GlobalKey>.generate(
      _editableMilestones.length,
      (_) => GlobalKey(),
    );
  }

  /// The gaps typed in the editor, cleaned. Empty means "use the app default",
  /// which is what the field's helper says.
  List<int> _parsedIntervals() => <int>[
        for (final part in _intervalsCtrl.text.split(RegExp(r'[^0-9]+')))
          if (part.isNotEmpty && (int.tryParse(part) ?? 0) > 0)
            int.parse(part),
      ];

  @override
  void dispose() {
    _intervalsCtrl.dispose();
    _titleCtrl.dispose();
    _hoursCtrl.dispose();
    _projectCtrl.dispose();
    _newTagCtrl.dispose();
    _newSubtaskCtrl.dispose();
    _newSubtaskFocus.dispose();
    super.dispose();
  }

  void _addTag([String? preset]) {
    final raw = (preset ?? _newTagCtrl.text).trim().replaceFirst(RegExp(r'^#+'), '');
    if (raw.isEmpty) return;
    if (!_tags.contains(raw)) {
      HapticService.tap();
      setState(() => _tags.add(raw));
    }
    if (preset == null) _newTagCtrl.clear();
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
                items: {
                  'عمل',
                  'دراسة',
                  'شخصي',
                  'صحة',
                  if (_category.trim().isNotEmpty) _category,
                }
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
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('مراجعة دورية'),
                subtitle: Text(
                  _reviewEnabled
                      ? 'هيرجع للمراجعة بعد: ${widget.reviewIntervals.map((d) => countWithUnit(d, 'يوم')).join(' / ')}'
                      : 'هدف عادي — مش هيدخل جدول المراجعات',
                  style: const TextStyle(fontSize: 11.5),
                ),
                value: _reviewEnabled,
                onChanged: (v) {
                  HapticService.tap();
                  setState(() => _reviewEnabled = v);
                },
              ),
              if (_reviewEnabled) ...[
                const SizedBox(height: 4),
                TextField(
                  controller: _intervalsCtrl,
                  keyboardType: TextInputType.text,
                  decoration: const InputDecoration(
                    labelText: 'فترات المراجعة لهذا الهدف (بالأيام)',
                    hintText: '٣ / ٧ / ٢١',
                    helperText: 'مفصولة بـ / أو فاصلة — سيبه فاضي لاستخدام الفترات العامة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              TextField(
                controller: _projectCtrl,
                decoration: const InputDecoration(
                  labelText: 'المشروع / القائمة (اختياري)',
                  hintText: 'مثلاً: مشروع التخرج، الشغل',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.folder_outlined),
                ),
              ),
              if (widget.existingProjects.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final proj in widget.existingProjects)
                      ActionChip(
                        label: Text(proj),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          HapticService.tap();
                          setState(() => _projectCtrl.text = proj);
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newTagCtrl,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addTag(),
                      decoration: const InputDecoration(
                        labelText: 'الوسوم (Tags)',
                        hintText: 'أضف وسماً مثل: برمجة',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.tag_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'إضافة وسم',
                    onPressed: _addTag,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (_tags.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final tag in _tags)
                      InputChip(
                        label: Text('#$tag'),
                        visualDensity: VisualDensity.compact,
                        onDeleted: () {
                          HapticService.tap();
                          setState(() => _tags.remove(tag));
                        },
                      ),
                  ],
                ),
              ],
              if (widget.existingTags.any((t) => !_tags.contains(t))) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final tag in widget.existingTags)
                      if (!_tags.contains(tag))
                        ActionChip(
                          label: Text('+#$tag'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _addTag(tag),
                        ),
                  ],
                ),
              ],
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
            final pendingTag = _newTagCtrl.text
                .trim()
                .replaceFirst(RegExp(r'^#+'), '');
            final finalTags = <String>[
              ..._tags,
              if (pendingTag.isNotEmpty && !_tags.contains(pendingTag))
                pendingTag,
            ];
            final goal = Goal(
              id: _goalId,
              title: title,
              category: _category,
              targetHours: targetH.clamp(1, 500),
              loggedHours: existing?.loggedHours ?? 0,
              loggedMinutes: existing?.totalLoggedMinutes ?? 0,
              deadline: _deadline,
              lastWorkedDate: existing?.lastWorkedDate,
              project: Goal.parseProject(_projectCtrl.text),
              tags: finalTags,
              milestones: _editableMilestones,
              // A new goal starts its review schedule today; an edited one
              // keeps whatever it already had (#175).
              reviewStartedDate: _reviewEnabled
                  ? (existing?.reviewStartedDate ??
                      formatDateKey(DateTime.now()))
                  : null,
              reviewIntervals: !_reviewEnabled
                  ? (existing?.reviewIntervals ?? const <int>[])
                  : _parsedIntervals().isEmpty
                      ? widget.reviewIntervals
                      : _parsedIntervals(),
              // Switching the schedule off and on again starts a fresh one
              // rather than resuming an old stage nobody remembers.
              reviewStage: _reviewEnabled ? (existing?.reviewStage ?? 0) : 0,
              lastReviewedDate:
                  _reviewEnabled ? existing?.lastReviewedDate : null,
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
