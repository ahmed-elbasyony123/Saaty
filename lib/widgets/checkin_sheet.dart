import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../models/app_models.dart';
import '../services/ai_autopilot_service.dart';
import '../services/app_log.dart';

class CheckinSheet extends StatefulWidget {
  final int initialHour;
  final String dateKey;
  final List<Goal> goals;
  final JournalEntry? existingEntry;
  final String? prefillText;
  final String? prefillGoalId;
  final void Function(JournalEntry entry) onSave;

  const CheckinSheet({
    super.key,
    required this.initialHour,
    required this.dateKey,
    required this.goals,
    required this.onSave,
    this.existingEntry,
    this.prefillText,
    this.prefillGoalId,
  });

  @override
  State<CheckinSheet> createState() => _CheckinSheetState();
}

class _CheckinSheetState extends State<CheckinSheet> {
  static const _categories = ['عمل', 'دراسة', 'شخصي', 'صحة', 'راحة', 'تشتت'];
  static const _quickTags = [
    ('برمجة 💻', 'عمل'),
    ('مذاكرة 📚', 'دراسة'),
    ('اجتماع 🤝', 'عمل'),
    ('قراءة 📖', 'دراسة'),
    ('رياضة 🏃', 'صحة'),
    ('راحة ☕', 'راحة'),
    ('تشتت سوشيال ⚠️', 'تشتت'),
  ];
  static const _moods = ['🔥', '😊', '😐', '😴'];

  late int _hour;
  late String _category;
  late String _mood;
  String? _goalId;
  late TextEditingController _textController;

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;
  bool _speechAvailable = false;
  bool _autoClassified = false;

  @override
  void initState() {
    super.initState();
    _hour = widget.existingEntry?.hour ?? widget.initialHour;
    _category = widget.existingEntry?.category ?? 'عمل';
    _mood = widget.existingEntry?.mood ?? '😊';
    _goalId = widget.existingEntry?.goalId ?? widget.prefillGoalId;
    _textController = TextEditingController(
      text: widget.existingEntry?.text ?? widget.prefillText ?? '',
    );
    _initSpeech();
  }

  Future<void> _initSpeech() async {
    try {
      final ok = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            if (mounted) setState(() => _isListening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _isListening = false);
        },
      );
      if (mounted) setState(() => _speechAvailable = ok);
    } catch (e, st) {
      logError('speechInit', e, st);
      if (mounted) setState(() => _speechAvailable = false);
    }
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
      return;
    }
    if (!_speechAvailable) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تأكد من منح صلاحية الميكروفون للتسجيل الصوتي'),
          ),
        );
      }
      return;
    }
    final existingText = _textController.text.trim();
    setState(() => _isListening = true);
    await _speech.listen(
      localeId: 'ar_EG',
      onResult: (result) {
        final spoken = result.recognizedWords.trim();
        if (spoken.isNotEmpty && mounted) {
          _textController.text =
              existingText.isEmpty ? spoken : '$existingText $spoken';
          _textController.selection = TextSelection.fromPosition(
            TextPosition(offset: _textController.text.length),
          );
        }
      },
    );
  }

  @override
  void dispose() {
    _speech.stop();
    _textController.dispose();
    super.dispose();
  }

  void _submit() {
    final txt = _textController.text.trim();
    if (txt.isEmpty) return;
    final entry = JournalEntry(
      id: widget.existingEntry?.id ??
          'e_${DateTime.now().millisecondsSinceEpoch}',
      date: widget.existingEntry?.date ?? widget.dateKey,
      hour: _hour,
      text: txt,
      category: _category,
      mood: _mood,
      goalId: _goalId,
      syncedToCalendar: widget.existingEntry?.syncedToCalendar ?? false,
    );
    widget.onSave(entry);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.existingEntry != null
                      ? 'تعديل سجل الساعة'
                      : 'ماذا عملت في الساعة الماضية؟',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _hour,
                    decoration: const InputDecoration(
                      labelText: 'الساعة',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: List.generate(
                      24,
                      (h) => DropdownMenuItem(
                        value: h,
                        child: Text(formatHourArabic(h)),
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) setState(() => _hour = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _category,
                    decoration: const InputDecoration(
                      labelText: 'التصنيف',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: _categories
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _category = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _quickTags.map((tag) {
                final (label, cat) = tag;
                return ActionChip(
                  label: Text(label, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() {
                      final cur = _textController.text.trim();
                      _textController.text = cur.isEmpty ? label : '$cur • $label';
                      _category = cat;
                      if (cat == 'تشتت') _mood = '😐';
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _textController,
              onChanged: (val) {
                if (widget.existingEntry != null || val.trim().length < 5) return;
                final auto = AiAutoPilotService.classifyText(val, widget.goals);
                setState(() {
                  _category = auto.category;
                  _mood = auto.mood;
                  if (auto.matchedGoalId != null) {
                    _goalId = auto.matchedGoalId;
                  }
                  _autoClassified = true;
                });
              },
              maxLines: 3,
              autofocus: true,
              decoration: InputDecoration(
                labelText: _isListening
                    ? 'جاري الاستماع لصوتك...'
                    : 'اكتب أو سجّل صوتياً ما أنجزته',
                hintText: 'مثلاً: أنهيت جزء من المشروع أو ذاكرت فصل جديد...',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _isListening ? 'إيقاف التسجيل' : 'تسجيل صوتي',
                  onPressed: _toggleListening,
                  icon: Icon(
                    _isListening ? Icons.mic : Icons.mic_none,
                    color: _isListening ? Colors.red : null,
                  ),
                ),
              ),
            ),
            if (_autoClassified)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '✨ تم التصنيف التلقائي ($_category • $_mood) — يمكنك التعديل يدوياً',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              value: widget.goals.any((g) => g.id == _goalId) ? _goalId : null,
              decoration: const InputDecoration(
                labelText: 'ربط بهدف (اختياري)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('بدون هدف محدد'),
                ),
                ...widget.goals.map(
                  (g) => DropdownMenuItem<String?>(
                    value: g.id,
                    child: Text(g.title, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _goalId = v),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('مستوى التركيز:', style: TextStyle(fontSize: 13)),
                Row(
                  children: _moods.map((m) {
                    final selected = m == _mood;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(m, style: const TextStyle(fontSize: 18)),
                        selected: selected,
                        onSelected: (_) => setState(() => _mood = m),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _submit,
              icon: const Icon(Icons.check),
              label: const Text('حفظ في الجورنال'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
