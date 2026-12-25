import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/haptic_service.dart';
import '../../widgets/adaptive_modal.dart';
import '../../widgets/milestone_priority.dart';
import '../../widgets/milestone_recurrence.dart';

/// Goal and milestone picker sheet for the current period card.
Future<void> showGoalMilestonePicker({
  required BuildContext context,
  required List<Goal> goals,
  required String? currentGoalId,
  required String? currentMilestoneId,
  required TextEditingController taskController,
  required ValueChanged<String?> onGoalChanged,
  required ValueChanged<String?>? onMilestoneChanged,
  required ValueChanged<String> onTaskChanged,
}) async {
  HapticService.tap();
  String? tempGoalId = currentGoalId;
  String? tempMsId = currentMilestoneId;
  await showAdaptiveModal<void>(
    context: context,
    desktopMaxWidth: SaatyDialogWidth.goalPicker,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (sheetCtx, setSheet) {
        final cs = Theme.of(sheetCtx).colorScheme;
        Goal? selected;
        for (final g in goals) {
          if (g.id == tempGoalId) {
            selected = g;
            break;
          }
        }
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'اختر المهمة والخطوة الفرعية',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  if (goals.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'لا توجد أهداف بعد — أضف هدفاً من تبويب الأهداف لربط وقت التركيز به.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else ...[
                    DropdownButtonFormField<String?>(
                      value: selected?.id,
                      decoration: const InputDecoration(
                        labelText: 'الهدف / المهمة الرئيسية',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.flag_rounded),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('بدون هدف محدد'),
                        ),
                        ...goals.map(
                          (g) => DropdownMenuItem<String?>(
                            value: g.id,
                            child: Text(
                              '${g.title} (${formatDurationMinutesArabic(g.totalLoggedMinutes)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        HapticService.select();
                        setSheet(() {
                          tempGoalId = v;
                          tempMsId = null;
                        });
                      },
                    ),
                    if (selected != null && selected.milestones.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'الخطوة الفرعية (Subtask)',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: const Text('الهدف بالكامل'),
                            selected: tempMsId == null,
                            onSelected: (_) {
                              HapticService.select();
                              setSheet(() => tempMsId = null);
                            },
                          ),
                          // This picker answers «أشتغل على إيه دلوقتي؟», so it
                          // lists the highest priority first, keeps the stored
                          // position as the tie-break inside a group, and puts
                          // subtasks with no priority last. The goals screen
                          // deliberately keeps the manual order instead:
                          // re-sorting a list under the user's finger would
                          // undo his own drag (#100).
                          ...sortMilestonesByPriority(selected.milestones).map(
                            (m) => ChoiceChip(
                              label: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  MilestonePriorityBadge(priority: m.priority),
                                  // A repeating subtask says so here too, or the
                                  // picker is a list of identical rows (#102).
                                  MilestoneRecurrenceBadge(
                                    recurrence: m.recurrence,
                                  ),
                                  Flexible(
                                    child: Text(
                                      m.spentMinutes > 0
                                          ? '${m.text} (${formatDurationMinutesArabic(m.spentMinutes)})'
                                          : m.text,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              selected: tempMsId == m.id,
                              avatar: m.done
                                  ? Icon(
                                      Icons.check_circle,
                                      size: 16,
                                      color: cs.primary,
                                    )
                                  : null,
                              onSelected: (_) {
                                HapticService.select();
                                setSheet(() => tempMsId = m.id);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      HapticService.medium();
                      onGoalChanged(tempGoalId);
                      onMilestoneChanged?.call(tempMsId);
                      if (selected != null) {
                        taskController.text = selected.title;
                        onTaskChanged(selected.title);
                      }
                      Navigator.of(sheetCtx).pop();
                    },
                    child: const Text('تأكيد الاختيار'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
