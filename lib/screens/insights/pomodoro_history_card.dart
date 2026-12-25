import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import 'insights_formatters.dart';

class PomodoroHistoryCard extends StatelessWidget {
  final List<Goal> goals;
  final List<PomodoroSession> sessions;
  final Future<void> Function(PomodoroSession)? onDeletePomodoroSession;

  const PomodoroHistoryCard({
    super.key,
    required this.goals,
    required this.sessions,
    required this.onDeletePomodoroSession,
  });

  /// What the badge says about this row. A cancelled or abandoned session is
  /// `isManual` too, so the label has to come from the reason first: calling
  /// one of them «يدوية» would say the user logged it by hand, which is the
  /// opposite of what happened (#92).
  static String _statusLabel(PomodoroSession session) {
    switch (session.endedReason) {
      case PomodoroSession.reasonCancelled:
        return 'ملغية • 0 XP';
      case PomodoroSession.reasonAbandoned:
        return 'متقطعة • 0 XP';
    }
    if (session.isManual) return 'يدوية • 0 XP';
    return '+${session.xpEarned} XP';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // The KPI counts sessions the user actually has. A cancelled or abandoned
    // row still appears in the list below, because it is a record of what
    // happened, but it is not a session and its minutes were never focus time
    // (#92).
    final counted = sessions.where((s) => s.countsAsSession).toList();
    final totalMinutes = counted.fold<int>(
      0,
      (sum, s) => sum + s.durationMinutes,
    );
    final goalMap = {for (final g in goals) g.id: g};

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '🍅 سجل جلسات البومودورو',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                if (sessions.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cs.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${counted.length} جلسة • ${formatMinutesAsDuration(totalMinutes)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'الجلسات الحية تمنح XP، بينما الجلسات اليدوية تُسجل للوقت فقط بدون XP',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (sessions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'لا توجد جلسات بومودورو مسجلة بعد. ابدأ أول جلسة من الرئيسية!',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
              )
            else
              ...sessions.take(30).map((session) {
                final goal = session.goalId != null
                    ? goalMap[session.goalId!]
                    : null;
                GoalMilestone? milestone;
                if (goal != null && session.milestoneId != null) {
                  for (final m in goal.milestones) {
                    if (m.id == session.milestoneId) {
                      milestone = m;
                      break;
                    }
                  }
                }
                final titleText = session.taskText.trim().isNotEmpty
                    ? session.taskText.trim()
                    : (goal?.title ?? 'جلسة تركيز');
                final subtitleParts = <String>[
                  session.date,
                  '${session.durationMinutes} د',
                  if (goal != null && titleText != goal.title) goal.title,
                  if (milestone != null) milestone.text,
                ];
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: session.isManual
                              ? cs.surfaceContainerHighest
                              : cs.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          session.isManual
                              ? Icons.edit_calendar_rounded
                              : (session.hardMode
                                    ? Icons.lock_rounded
                                    : Icons.timer_rounded),
                          size: 20,
                          color: session.isManual
                              ? cs.onSurfaceVariant
                              : cs.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              titleText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitleParts.join(' • '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: session.isManual
                                  ? cs.surfaceContainerHighest
                                  : const Color(0xFF16A34A).withOpacity(0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _statusLabel(session),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: session.isManual
                                    ? cs.onSurfaceVariant
                                    : const Color(0xFF15803D),
                              ),
                            ),
                          ),
                          if (onDeletePomodoroSession != null)
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (dCtx) => AlertDialog(
                                    title: const Text('حذف جلسة البومودورو؟'),
                                    content: Text(
                                      'سيتم حذف جلسة ${session.durationMinutes} دقيقة وخصم وقتها من الهدف المرتبط.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(dCtx).pop(false),
                                        child: const Text('إلغاء'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.of(dCtx).pop(true),
                                        child: const Text('حذف'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await onDeletePomodoroSession!(session);
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: cs.error,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
