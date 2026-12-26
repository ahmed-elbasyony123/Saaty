import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/haptic_service.dart';
import '../../widgets/adaptive_modal.dart';

/// Manual Pomodoro entry sheet: log a session that was not timed in the app.
Future<void> showManualPomodoroSheet({
  required BuildContext context,
  required AppSettings settings,
  required List<Goal> goals,
  required String? currentGoalId,
  required String? currentMilestoneId,
  required TextEditingController taskController,
  required Future<int> Function({
    required int durationMinutes,
    String? goalId,
    String? milestoneId,
    String taskText,
    String? dateKey,
    bool isManual,
    bool hardMode,
    bool alreadyCountedMinutesInTodayStats,
    List<PomodoroSegment> segments,
  })?
  onRecordPomodoroSession,
  required void Function(int addMinutes, bool completedPomodoro) onStatsUpdated,
}) async {
  HapticService.tap();
  await showAdaptiveModal<void>(
    context: context,
    desktopMaxWidth: SaatyDialogWidth.manualPomodoro,
    builder: (sheetCtx) => _ManualPomodoroSheet(
      parentContext: context,
      settings: settings,
      goals: goals,
      currentGoalId: currentGoalId,
      currentMilestoneId: currentMilestoneId,
      initialNote: taskController.text.trim(),
      onRecordPomodoroSession: onRecordPomodoroSession,
      onStatsUpdated: onStatsUpdated,
    ),
  );
}

class _ManualPomodoroSheet extends StatefulWidget {
  const _ManualPomodoroSheet({
    required this.parentContext,
    required this.settings,
    required this.goals,
    required this.currentGoalId,
    required this.currentMilestoneId,
    required this.initialNote,
    required this.onRecordPomodoroSession,
    required this.onStatsUpdated,
  });

  final BuildContext parentContext;
  final AppSettings settings;
  final List<Goal> goals;
  final String? currentGoalId;
  final String? currentMilestoneId;
  final String initialNote;
  final Future<int> Function({
    required int durationMinutes,
    String? goalId,
    String? milestoneId,
    String taskText,
    String? dateKey,
    bool isManual,
    bool hardMode,
    bool alreadyCountedMinutesInTodayStats,
    List<PomodoroSegment> segments,
  })? onRecordPomodoroSession;
  final void Function(int addMinutes, bool completedPomodoro) onStatsUpdated;

  @override
  State<_ManualPomodoroSheet> createState() => _ManualPomodoroSheetState();
}

class _ManualPomodoroSheetState extends State<_ManualPomodoroSheet> {
  late int durationMin;
  late final TextEditingController customCtrl;
  late final TextEditingController noteCtrl;
  String? goalId;
  String? milestoneId;
  late String dateKey;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    durationMin = widget.settings.focusMinutes;
    customCtrl = TextEditingController(text: '$durationMin');
    noteCtrl = TextEditingController(text: widget.initialNote);
    goalId = widget.currentGoalId;
    milestoneId = widget.currentMilestoneId;
    dateKey = formatDateKey(DateTime.now());
  }

  @override
  void dispose() {
    customCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  void setSheet(VoidCallback fn) => setState(fn);

  @override
  Widget build(BuildContext sheetCtx) {
    final goals = widget.goals;
    final onRecordPomodoroSession = widget.onRecordPomodoroSession;
    final onStatsUpdated = widget.onStatsUpdated;
    final context = widget.parentContext;
    Goal? selectedGoal;
    for (final g in goals) {
      if (g.id == goalId) {
        selectedGoal = g;
        break;
      }
    }
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'إضافة جلسة بومودورو / مذاكرة يدوياً',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'مدة الجلسة (بالدقائق)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [15, 25, 45, 60, 90].map((m) {
                      return ChoiceChip(
                        label: Text('$m د'),
                        selected: durationMin == m,
                        onSelected: (_) {
                          HapticService.select();
                          setSheet(() {
                            durationMin = m;
                            customCtrl.text = '$m';
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: customCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'أو أدخل مدة مخصصة (دقيقة)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) {
                      final parsed = int.tryParse(v.trim());
                      if (parsed != null && parsed > 0) {
                        setSheet(() => durationMin = parsed.clamp(1, 360));
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  if (goals.isNotEmpty) ...[
                    DropdownButtonFormField<String?>(
                      value: selectedGoal?.id,
                      decoration: const InputDecoration(
                        labelText: 'الهدف / المهمة (اختياري)',
                        border: OutlineInputBorder(),
                        isDense: true,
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
                              g.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        HapticService.select();
                        setSheet(() {
                          goalId = v;
                          milestoneId = null;
                        });
                      },
                    ),
                    if (selectedGoal != null &&
                        selectedGoal.milestones.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String?>(
                        value:
                            selectedGoal.milestones.any(
                              (m) => m.id == milestoneId,
                            )
                            ? milestoneId
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'الخطوة الفرعية (اختياري)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('الهدف بالكامل'),
                          ),
                          ...selectedGoal.milestones.map(
                            (m) => DropdownMenuItem<String?>(
                              value: m.id,
                              child: Text(
                                m.text,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          HapticService.select();
                          setSheet(() => milestoneId = v);
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ماذا ذاكرت أو أنجزت؟ (اختياري)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final initDt =
                          DateTime.tryParse(dateKey) ?? DateTime.now();
                      final picked = await showDatePicker(
                        context: sheetCtx,
                        initialDate: initDt,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null && mounted) {
                        setSheet(() => dateKey = formatDateKey(picked));
                      }
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'تاريخ الجلسة',
                        border: OutlineInputBorder(),
                        isDense: true,
                        prefixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                      ),
                      child: Text(dateKey),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            setSheet(() => _saving = true);
                            try {
                              final mins =
                                  (int.tryParse(customCtrl.text.trim()) ??
                                          durationMin)
                                      .clamp(1, 360);
                              HapticService.success();
                              if (onRecordPomodoroSession != null) {
                                await onRecordPomodoroSession(
                                  durationMinutes: mins,
                                  goalId: goalId,
                                  milestoneId: milestoneId,
                                  taskText: noteCtrl.text.trim(),
                                  dateKey: dateKey,
                                  isManual: true,
                                  hardMode: false,
                                  alreadyCountedMinutesInTodayStats: false,
                                  // A manual entry covers one subtask; it is never split.
                                  segments: const [],
                                );
                              } else {
                                onStatsUpdated(mins, true);
                              }
                              if (!sheetCtx.mounted) return;
                              Navigator.of(sheetCtx).pop();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'تمت إضافة جلسة $mins دقيقة للسجل (جلسة يدوية • بدون XP) ✓',
                                  ),
                                ),
                              );
                            } finally {
                              if (mounted) setSheet(() => _saving = false);
                            }
                          },
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('حفظ الجلسة'),
                  ),
                ],
              ),
            ),
          ),
        );
  }
}
