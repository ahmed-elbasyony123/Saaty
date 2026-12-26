import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../models/date_keys.dart';
import '../services/haptic_service.dart';
import '../theme/desktop_theme.dart';
import '../widgets/desktop/desktop_grid.dart';
import '../widgets/swipe_reveal_delete.dart';

/// The four quadrants of the Eisenhower prioritization matrix.
enum EisenhowerQuadrant { doNow, schedule, delegate, eliminate }

/// Classifies a [GoalMilestone] into an Eisenhower quadrant using its explicit
/// priority (`P1..P4`) and whether its due date is urgent (overdue / today /
/// tomorrow).
EisenhowerQuadrant classifyMilestoneForEisenhower(
  GoalMilestone m, {
  DateTime? now,
}) {
  final daysLeft =
      m.dueDate == null ? null : daysUntilDateKey(m.dueDate, now: now);
  final urgent = daysLeft != null && daysLeft <= 1;
  return switch (m.priority) {
    1 => EisenhowerQuadrant.doNow,
    2 => urgent ? EisenhowerQuadrant.doNow : EisenhowerQuadrant.schedule,
    3 => EisenhowerQuadrant.delegate,
    4 => EisenhowerQuadrant.eliminate,
    _ => urgent
        ? EisenhowerQuadrant.delegate
        : (m.dueDate != null
            ? EisenhowerQuadrant.schedule
            : EisenhowerQuadrant.eliminate),
  };
}

/// Maps moving a task into [quadrant] back to a canonical priority rank (`1..4`).
int priorityForEisenhowerQuadrant(EisenhowerQuadrant q) => switch (q) {
      EisenhowerQuadrant.doNow => 1,
      EisenhowerQuadrant.schedule => 2,
      EisenhowerQuadrant.delegate => 3,
      EisenhowerQuadrant.eliminate => 4,
    };

/// Distinct, high-contrast semantic colors for each quadrant that harmonize
/// with Saaty's warm paper light theme (`#F6F5F1`) and cool navy dark theme
/// (`#0F172A`) without blending into the canvas.
@immutable
class EisenhowerQuadrantTheme {
  const EisenhowerQuadrantTheme({
    required this.accent,
    required this.surfaceTint,
    required this.border,
    required this.badgeBg,
    required this.badgeFg,
    required this.title,
    required this.subtitle,
    required this.shortTag,
    required this.icon,
  });

  final Color accent;
  final Color surfaceTint;
  final Color border;
  final Color badgeBg;
  final Color badgeFg;
  final String title;
  final String subtitle;
  final String shortTag;
  final IconData icon;

  static EisenhowerQuadrantTheme of(
    EisenhowerQuadrant q,
    Brightness brightness,
  ) {
    final isDark = brightness == Brightness.dark;
    return switch (q) {
      EisenhowerQuadrant.doNow => EisenhowerQuadrantTheme(
          accent: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
          surfaceTint:
              isDark ? const Color(0xFF2A151B) : const Color(0xFFFEF2F2),
          border: isDark ? const Color(0xFF991B1B) : const Color(0xFFFCA5A5),
          badgeBg: isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFEE2E2),
          badgeFg: isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B),
          title: 'افعل الآن',
          subtitle: 'عاجل ومهم',
          shortTag: 'Q1',
          icon: Icons.priority_high_rounded,
        ),
      EisenhowerQuadrant.schedule => EisenhowerQuadrantTheme(
          accent: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E),
          surfaceTint:
              isDark ? const Color(0xFF0F2929) : const Color(0xFFF0FDFA),
          border: isDark ? const Color(0xFF115E59) : const Color(0xFF5EEAD4),
          badgeBg: isDark ? const Color(0xFF115E59) : const Color(0xFFCCFBF1),
          badgeFg: isDark ? const Color(0xFFCCFBF1) : const Color(0xFF115E59),
          title: 'خطّط له',
          subtitle: 'مهم وغير عاجل',
          shortTag: 'Q2',
          icon: Icons.event_available_rounded,
        ),
      EisenhowerQuadrant.delegate => EisenhowerQuadrantTheme(
          accent: isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
          surfaceTint:
              isDark ? const Color(0xFF2A2111) : const Color(0xFFFFFBEB),
          border: isDark ? const Color(0xFF92400E) : const Color(0xFFFCD34D),
          badgeBg: isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7),
          badgeFg: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
          title: 'فوّض / قلّص',
          subtitle: 'عاجل وغير مهم',
          shortTag: 'Q3',
          icon: Icons.swap_horiz_rounded,
        ),
      EisenhowerQuadrant.eliminate => EisenhowerQuadrantTheme(
          accent: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
          surfaceTint:
              isDark ? const Color(0xFF182235) : const Color(0xFFF8FAFC),
          border: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
          badgeBg: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          badgeFg: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
          title: 'لاحقاً / احذف',
          subtitle: 'غير عاجل وغير مهم',
          shortTag: 'Q4',
          icon: Icons.inventory_2_outlined,
        ),
    };
  }
}

class _MatrixEntry {
  const _MatrixEntry({
    required this.goal,
    required this.milestone,
    required this.quadrant,
  });

  final Goal goal;
  final GoalMilestone milestone;
  final EisenhowerQuadrant quadrant;
}

/// Optional Eisenhower Matrix screen (`عاجل / مهم`) answering
/// «أعمل إيه النهاردة؟» at a glance. Disabled by default and toggled from
/// Settings -> التبويبات السفلية (or الميزات).
///
/// On tablets and laptops it renders a TickTick-style symmetrical 2×2 grid of
/// independently scrollable quadrants supporting drag-and-drop between boxes
/// and swipe-then-click delete.
class EisenhowerScreen extends StatefulWidget {
  const EisenhowerScreen({
    super.key,
    required this.goals,
    required this.onToggleMilestone,
    required this.onSetMilestonePriority,
    required this.onFocusGoal,
    this.onDeleteMilestone,
    this.onAddForQuadrant,
    this.now,
  });

  final List<Goal> goals;
  final void Function(String goalId, String milestoneId, bool done)
      onToggleMilestone;
  final void Function(String goalId, String milestoneId, int? priority)
      onSetMilestonePriority;
  final ValueChanged<Goal> onFocusGoal;
  final void Function(String goalId, String milestoneId)? onDeleteMilestone;
  final void Function(int priority)? onAddForQuadrant;
  final DateTime? now;

  @override
  State<EisenhowerScreen> createState() => _EisenhowerScreenState();
}

class _EisenhowerScreenState extends State<EisenhowerScreen> {
  final SwipeRevealController _swipeController = SwipeRevealController();
  bool _showCompleted = false;
  EisenhowerQuadrant? _mobileFilter;

  @override
  void dispose() {
    _swipeController.dispose();
    super.dispose();
  }

  List<_MatrixEntry> _collectEntries() {
    final ref = widget.now ?? DateTime.now();
    final items = <_MatrixEntry>[];
    for (final g in widget.goals) {
      if (g.isDeleted) continue;
      for (final m in g.milestones) {
        if (!_showCompleted && m.done) continue;
        items.add(
          _MatrixEntry(
            goal: g,
            milestone: m,
            quadrant: classifyMilestoneForEisenhower(m, now: ref),
          ),
        );
      }
    }
    return items;
  }

  Map<EisenhowerQuadrant, List<_MatrixEntry>> _grouped(
    List<_MatrixEntry> all,
  ) {
    final map = <EisenhowerQuadrant, List<_MatrixEntry>>{
      for (final q in EisenhowerQuadrant.values) q: [],
    };
    for (final item in all) {
      map[item.quadrant]!.add(item);
    }
    return map;
  }

  void _moveEntryToQuadrant(_MatrixEntry entry, EisenhowerQuadrant target) {
    if (entry.quadrant == target) return;
    _swipeController.close();
    HapticService.medium();
    widget.onSetMilestonePriority(
      entry.goal.id,
      entry.milestone.id,
      priorityForEisenhowerQuadrant(target),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _collectEntries();
    final grouped = _grouped(all);
    final isWide = MediaQuery.sizeOf(context).width >= 760;
    final desktop = SaatyPaletteScope.maybeMetricsOf(context);
    final brightness = Theme.of(context).brightness;

    final body = (desktop != null || isWide)
        ? _buildMatrixLayout(context, grouped, brightness, desktop != null)
        : _buildMobileLayout(context, grouped, brightness);

    return SwipeRevealScope(
      controller: _swipeController,
      child: body,
    );
  }

  Widget _buildHeader(BuildContext context, int totalOpen) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'مصفوفة أيزنهاور',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              Text(
                totalOpen == 0
                    ? 'أعمل إيه النهاردة؟ كل مهامك فاضية أو منجزة 🎉'
                    : 'أعمل إيه النهاردة؟ $totalOpen مهمة مصنّفة حسب الأهمية والاستعجال',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        FilterChip(
          avatar: const Icon(Icons.done_all_rounded, size: 16),
          label: const Text('المكتمل'),
          selected: _showCompleted,
          visualDensity: VisualDensity.compact,
          onSelected: (v) {
            HapticService.tap();
            setState(() => _showCompleted = v);
          },
        ),
      ],
    );
  }

  Widget _buildMatrixLayout(
    BuildContext context,
    Map<EisenhowerQuadrant, List<_MatrixEntry>> grouped,
    Brightness brightness,
    bool insideDesktopShell,
  ) {
    final total = grouped.values.fold<int>(0, (s, l) => s + l.length);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        insideDesktopShell ? 0 : 16,
        16,
        insideDesktopShell ? 0 : 16,
        16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (insideDesktopShell)
            DesktopScreenHeader(
              title: 'مصفوفة أيزنهاور',
              subtitle: total == 0
                  ? 'أعمل إيه النهاردة؟ كل مهامك منجزة 🎉'
                  : 'أعمل إيه النهاردة؟ $total مهمة — اسحب المهمة لنقلها بين المربعات',
              trailing: FilterChip(
                avatar: const Icon(Icons.done_all_rounded, size: 16),
                label: const Text('عرض المكتمل'),
                selected: _showCompleted,
                onSelected: (v) {
                  HapticService.tap();
                  setState(() => _showCompleted = v);
                },
              ),
            )
          else
            _buildHeader(context, total),
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxHeight >= 460) {
                  return Column(
                    children: [
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _quadrantCard(
                                context,
                                EisenhowerQuadrant.doNow,
                                grouped[EisenhowerQuadrant.doNow]!,
                                brightness,
                                expandedScroll: true,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _quadrantCard(
                                context,
                                EisenhowerQuadrant.schedule,
                                grouped[EisenhowerQuadrant.schedule]!,
                                brightness,
                                expandedScroll: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _quadrantCard(
                                context,
                                EisenhowerQuadrant.delegate,
                                grouped[EisenhowerQuadrant.delegate]!,
                                brightness,
                                expandedScroll: true,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _quadrantCard(
                                context,
                                EisenhowerQuadrant.eliminate,
                                grouped[EisenhowerQuadrant.eliminate]!,
                                brightness,
                                expandedScroll: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }
                return SingleChildScrollView(
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _quadrantCard(
                              context,
                              EisenhowerQuadrant.doNow,
                              grouped[EisenhowerQuadrant.doNow]!,
                              brightness,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _quadrantCard(
                              context,
                              EisenhowerQuadrant.schedule,
                              grouped[EisenhowerQuadrant.schedule]!,
                              brightness,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _quadrantCard(
                              context,
                              EisenhowerQuadrant.delegate,
                              grouped[EisenhowerQuadrant.delegate]!,
                              brightness,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _quadrantCard(
                              context,
                              EisenhowerQuadrant.eliminate,
                              grouped[EisenhowerQuadrant.eliminate]!,
                              brightness,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    Map<EisenhowerQuadrant, List<_MatrixEntry>> grouped,
    Brightness brightness,
  ) {
    final total = grouped.values.fold<int>(0, (s, l) => s + l.length);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final quadrantsToShow = _mobileFilter == null
        ? EisenhowerQuadrant.values
        : [_mobileFilter!];

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 96 + bottomInset),
      children: [
        _buildHeader(context, total),
        const SizedBox(height: 12),
        // Compact 2x2 tappable overview counter cards (also valid drop targets).
        Row(
          children: [
            Expanded(
              child: _summaryTile(
                EisenhowerQuadrant.doNow,
                grouped[EisenhowerQuadrant.doNow]!.length,
                brightness,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _summaryTile(
                EisenhowerQuadrant.schedule,
                grouped[EisenhowerQuadrant.schedule]!.length,
                brightness,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _summaryTile(
                EisenhowerQuadrant.delegate,
                grouped[EisenhowerQuadrant.delegate]!.length,
                brightness,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _summaryTile(
                EisenhowerQuadrant.eliminate,
                grouped[EisenhowerQuadrant.eliminate]!.length,
                brightness,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        for (final q in quadrantsToShow) ...[
          _quadrantCard(context, q, grouped[q]!, brightness),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _summaryTile(
    EisenhowerQuadrant q,
    int count,
    Brightness brightness,
  ) {
    final t = EisenhowerQuadrantTheme.of(q, brightness);
    final selected = _mobileFilter == q;
    return DragTarget<_MatrixEntry>(
      onWillAcceptWithDetails: (details) => details.data.quadrant != q,
      onAcceptWithDetails: (details) => _moveEntryToQuadrant(details.data, q),
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;
        return Material(
          color: isHovered
              ? Color.alphaBlend(t.accent.withValues(alpha: 0.14), t.surfaceTint)
              : t.surfaceTint,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              HapticService.tap();
              setState(() => _mobileFilter = selected ? null : q);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: (selected || isHovered) ? t.accent : t.border,
                  width: (selected || isHovered) ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${t.shortTag} • ${t.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: t.accent,
                          ),
                        ),
                        Text(
                          t.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: t.badgeFg.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: t.badgeBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: t.badgeFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _quadrantCard(
    BuildContext context,
    EisenhowerQuadrant q,
    List<_MatrixEntry> entries,
    Brightness brightness, {
    bool expandedScroll = false,
  }) {
    final t = EisenhowerQuadrantTheme.of(q, brightness);
    final cs = Theme.of(context).colorScheme;
    final cardSurface = SaatyPaletteScope.paletteOf(context).card;

    return DragTarget<_MatrixEntry>(
      onWillAcceptWithDetails: (details) => details.data.quadrant != q,
      onAcceptWithDetails: (details) => _moveEntryToQuadrant(details.data, q),
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;
        final bgColor = isHovered
            ? Color.alphaBlend(t.accent.withValues(alpha: 0.10), t.surfaceTint)
            : t.surfaceTint;

        Widget buildTaskList() {
          if (entries.isEmpty) {
            final empty = Text(
              'اسحب مهمة هنا أو اضغط + للإضافة',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurfaceVariant.withValues(alpha: 0.78),
              ),
            );
            if (expandedScroll) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: empty,
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: empty,
            );
          }

          final rows = Column(
            children: [
              for (final item in entries)
                _buildTaskRow(
                  context,
                  item,
                  t,
                  brightness,
                  cardSurface,
                  cs,
                ),
            ],
          );

          if (expandedScroll) {
            // SingleChildScrollView + Column (not ListView) keeps matrix mode
            // distinct from mobile scrolling in widget checks.
            return Scrollbar(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: rows,
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: rows,
          );
        }

        return AnimatedContainer(
          key: ValueKey('eisenhower-quadrant-${q.name}'),
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isHovered ? t.accent : t.border,
              width: isHovered ? 2.4 : 1.2,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize:
                expandedScroll ? MainAxisSize.max : MainAxisSize.min,
            children: [
              // High-contrast 3.5px semantic top bar so importance never blends in.
              Container(height: 3.5, color: t.accent),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: t.badgeBg,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(t.icon, size: 17, color: t.accent),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w900,
                                    color: t.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: t.badgeBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${t.shortTag} • ${entries.length}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: t.badgeFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            t.subtitle,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.onAddForQuadrant != null)
                      IconButton(
                        tooltip: 'إضافة مهمة في ${t.title}',
                        icon: Icon(
                          Icons.add_circle_outline_rounded,
                          color: t.accent,
                        ),
                        onPressed: () {
                          HapticService.tap();
                          widget.onAddForQuadrant!(
                            priorityForEisenhowerQuadrant(q),
                          );
                        },
                      ),
                  ],
                ),
              ),
              if (expandedScroll)
                Expanded(child: buildTaskList())
              else
                buildTaskList(),
              if (isHovered)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  color: t.accent.withValues(alpha: 0.16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.move_to_inbox_rounded,
                        size: 16,
                        color: t.accent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'أفلت هنا لنقلها إلى ${t.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: t.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _dragFeedback(
    _MatrixEntry item,
    EisenhowerQuadrantTheme t,
    Color cardSurface,
    ColorScheme cs,
  ) {
    return Material(
      elevation: 8,
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cardSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: t.accent, width: 1.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.drag_indicator_rounded, size: 18, color: t.accent),
                const SizedBox(width: 6),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.milestone.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                      Text(
                        item.goal.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTaskRow(
    BuildContext context,
    _MatrixEntry item,
    EisenhowerQuadrantTheme t,
    Brightness brightness,
    Color cardSurface,
    ColorScheme cs,
  ) {
    final handleIcon = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Icon(
        Icons.drag_indicator_rounded,
        size: 18,
        color: cs.onSurfaceVariant.withValues(alpha: 0.7),
      ),
    );

    final cardContent = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.border.withValues(alpha: 0.65)),
      ),
      child: Row(
        children: [
          Draggable<_MatrixEntry>(
            key: Key('eisenhower_drag_${item.goal.id}_${item.milestone.id}'),
            data: item,
            onDragStarted: () {
              _swipeController.close();
              HapticService.select();
            },
            feedback: _dragFeedback(item, t, cardSurface, cs),
            childWhenDragging: Opacity(opacity: 0.35, child: handleIcon),
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: handleIcon,
            ),
          ),
          Checkbox(
            value: item.milestone.done,
            activeColor: t.accent,
            visualDensity: VisualDensity.compact,
            onChanged: (v) {
              HapticService.tap();
              widget.onToggleMilestone(
                item.goal.id,
                item.milestone.id,
                v ?? false,
              );
            },
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.milestone.text,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    decoration:
                        item.milestone.done ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      item.goal.project != null
                          ? '${item.goal.project} • ${item.goal.title}'
                          : item.goal.title,
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    if (item.milestone.dueDate != null)
                      Text(
                        '📅 ${item.milestone.dueDate}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: t.accent,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'ركّز على المهمة',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.play_circle_outline_rounded,
              size: 20,
              color: t.accent,
            ),
            onPressed: () {
              HapticService.medium();
              widget.onFocusGoal(item.goal);
            },
          ),
          PopupMenuButton<EisenhowerQuadrant>(
            tooltip: 'نقل إلى مربع آخر',
            icon: Icon(
              Icons.drive_file_move_outlined,
              size: 19,
              color: cs.onSurfaceVariant,
            ),
            onSelected: (target) => _moveEntryToQuadrant(item, target),
            itemBuilder: (_) => [
              for (final target in EisenhowerQuadrant.values)
                PopupMenuItem(
                  value: target,
                  child: Text(
                    '${EisenhowerQuadrantTheme.of(target, brightness).shortTag} — ${EisenhowerQuadrantTheme.of(target, brightness).title}',
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    final swipeableCard = SwipeRevealDelete(
      itemId: '${item.goal.id}_${item.milestone.id}',
      enabled: widget.onDeleteMilestone != null,
      borderRadius: BorderRadius.circular(12),
      deleteButtonKey:
          Key('eisenhower_delete_${item.goal.id}_${item.milestone.id}'),
      onDelete: () =>
          widget.onDeleteMilestone?.call(item.goal.id, item.milestone.id),
      child: cardContent,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: LongPressDraggable<_MatrixEntry>(
        delay: const Duration(milliseconds: 220),
        data: item,
        onDragStarted: () {
          _swipeController.close();
          HapticService.select();
        },
        feedback: _dragFeedback(item, t, cardSurface, cs),
        childWhenDragging: Opacity(opacity: 0.35, child: swipeableCard),
        child: swipeableCard,
      ),
    );
  }
}
