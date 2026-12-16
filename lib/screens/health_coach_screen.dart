import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../widgets/saaty_lottie.dart';
import '../services/health_coach_service.dart';

class HealthCoachScreen extends StatefulWidget {
  final List<JournalEntry> entries;
  final List<Goal> goals;
  final List<HealthLog> healthLogs;
  final Future<void> Function(HealthLog log) onSaveHealthLog;

  const HealthCoachScreen({
    super.key,
    required this.entries,
    required this.goals,
    required this.healthLogs,
    required this.onSaveHealthLog,
  });

  @override
  State<HealthCoachScreen> createState() => _HealthCoachScreenState();
}

class _HealthCoachScreenState extends State<HealthCoachScreen> {
  double _sleepHours = 7.5;
  int _activityMin = 30;
  final _stepsCtrl = TextEditingController(text: '6000');
  final _chatCtrl = TextEditingController();
  final List<Map<String, String>> _messages = [
    {
      'role': 'ai',
      'text':
          'أهلاً! أنا مدرب ساعتي المحلي — أعمل 100% على جهازك بدون إنترنت وبخصوصية كاملة. اسألني عن وقت ذروة تركيزك، تأثير نومك، أو أهدافك المتأخرة!',
    },
  ];

  @override
  void initState() {
    super.initState();
    final today = formatDateKey(DateTime.now());
    final match = widget.healthLogs.where((h) => h.date == today).toList();
    if (match.isNotEmpty) {
      _sleepHours = match.first.sleepHours;
      _activityMin = match.first.activityMinutes;
      _stepsCtrl.text = match.first.steps.toString();
    }
  }

  @override
  void dispose() {
    _stepsCtrl.dispose();
    _chatCtrl.dispose();
    super.dispose();
  }

  void _askLocalCoach(String q) {
    final trimmed = q.trim();
    if (trimmed.isEmpty) return;
    final reply = HealthCoachService.answerLocally(
      question: trimmed,
      entries: widget.entries,
      goals: widget.goals,
      healthLogs: widget.healthLogs,
    );
    setState(() {
      _messages.add({'role': 'user', 'text': trimmed});
      _messages.add({'role': 'ai', 'text': reply});
    });
    _chatCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sleepReport = HealthCoachService.correlateSleepWithFocus(
      healthLogs: widget.healthLogs,
      entries: widget.entries,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('الصحة والمدرب المحلي (Offline AI)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Center(
            child: SaatyLottie(
              assetName: 'mascot_sleepy_burnout.json',
              size: 115,
              fallbackIcon: Icons.bedtime_rounded,
              fallbackColor: Color(0xFF1CB0F6),
            ),
          ),
          const SizedBox(height: 8),
          // Health & Sleep Logger Card
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: cs.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.bedtime_outlined, color: Colors.indigo),
                      SizedBox(width: 8),
                      Text(
                        'سجل النوم والنشاط اليومي (Health Connect Ready)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('ساعات النوم الليلة الماضية: ${_sleepHours.toStringAsFixed(1)} ساعة'),
                  Slider(
                    value: _sleepHours,
                    min: 3.0,
                    max: 12.0,
                    divisions: 18,
                    label: '${_sleepHours.toStringAsFixed(1)} س',
                    onChanged: (v) => setState(() => _sleepHours = v),
                  ),
                  Text('دقائق النشاط / المشي اليوم: $_activityMin دقيقة'),
                  Slider(
                    value: _activityMin.toDouble(),
                    min: 0,
                    max: 120,
                    divisions: 24,
                    label: '$_activityMin د',
                    onChanged: (v) => setState(() => _activityMin = v.round()),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _stepsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'الخطوات',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: () async {
                          await widget.onSaveHealthLog(
                            HealthLog(
                              date: formatDateKey(DateTime.now()),
                              sleepHours: _sleepHours,
                              steps: int.tryParse(_stepsCtrl.text.trim()) ?? 0,
                              activityMinutes: _activityMin,
                            ),
                          );
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم حفظ بيانات النوم والنشاط ✓'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.check, size: 18),
                        label: const Text('حفظ'),
                      ),
                    ],
                  ),
                  const Divider(height: 22),
                  Text(
                    '📊 ${sleepReport.insight}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: cs.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // On-Device Local AI Coach Card
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: cs.primary.withOpacity(0.45), width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.psychology_alt_outlined, color: cs.primary),
                      const SizedBox(width: 8),
                      const Text(
                        'المدرب الذكي المحلي (بدون إنترنت 100%)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        label: const Text('متى أفضل وقت أذاكر؟'),
                        onPressed: () => _askLocalCoach('متى أفضل وقت أذاكر؟'),
                      ),
                      ActionChip(
                        label: const Text('تأثير النوم على تركيزي'),
                        onPressed: () => _askLocalCoach('تأثير النوم على تركيزي'),
                      ),
                      ActionChip(
                        label: const Text('أكثر هدف متأخر'),
                        onPressed: () => _askLocalCoach('أكثر هدف متأخر'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ..._messages.map((m) {
                    final isUser = m['role'] == 'user';
                    return Align(
                      alignment: isUser
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: isUser
                              ? cs.primary
                              : cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          m['text']!,
                          style: TextStyle(
                            color: isUser ? cs.onPrimary : cs.onSurface,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _chatCtrl,
                          decoration: const InputDecoration(
                            hintText: 'اسأل مدربك المحلي...',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: _askLocalCoach,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: () => _askLocalCoach(_chatCtrl.text),
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
