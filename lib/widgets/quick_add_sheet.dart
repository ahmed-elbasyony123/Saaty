import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/app_models.dart';
import '../platform/platform.dart';
import '../services/arabic_quick_add_parser.dart';
import '../services/haptic_service.dart';
import '../services/recurrence_service.dart';
import 'adaptive_modal.dart';

/// What the quick add hands back: the title that is left, and the values the
/// chips ended up with.
class QuickAddDraft {
  const QuickAddDraft({
    required this.title,
    this.goalId,
    this.date,
    this.time,
    this.recurrence,
  });

  final String title;
  final String? goalId;
  final String? date;
  final String? time;
  final RecurrenceRule? recurrence;
}

/// One line in, a subtask with chips out (#104).
///
/// The chips are a live preview: they appear as the text changes, each one is
/// editable with a tap and dismissible with its ×, and what the parser did not
/// understand stays in the title untouched. Nothing is guessed: a fact exists
/// only when the parser matched a rule with certainty, or the user set it
/// himself.
class QuickAddSheet extends StatefulWidget {
  const QuickAddSheet({
    super.key,
    required this.goals,
    required this.onSave,
    this.now,
    this.initialGoalId,
    this.initialText = '',
    this.parser = const ArabicQuickAddParser(),
    this.enableVoice = true,
  });

  final List<Goal> goals;
  final Future<void> Function(QuickAddDraft draft) onSave;

  /// The clock the parser reads «بكرة» against. Injected so a test can pin it.
  final DateTime? now;

  final String? initialGoalId;
  final String initialText;
  final ArabicQuickAddParser parser;

  /// Off in tests: the microphone is a plugin and has nothing to say there.
  final bool enableVoice;

  @override
  State<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<QuickAddSheet> {
  late final TextEditingController _controller;
  late QuickAddParse _parse;
  String? _goalId;

  stt.SpeechToText? _speech;
  bool _isListening = false;
  bool _speechAvailable = false;
  bool _saving = false;

  DateTime get _now => widget.now ?? DateTime.now();

  bool get _supportsVoice =>
      widget.enableVoice && AppDependencies.current.capabilities.supportsVoiceDictation;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _goalId = widget.initialGoalId;
    _parse = widget.parser.parse(_controller.text, now: _now);
    if (_supportsVoice) _initSpeech();
  }

  @override
  void dispose() {
    _controller.dispose();
    _speech?.stop();
    super.dispose();
  }

  void _reparse() {
    setState(() {
      _parse = widget.parser.parse(_controller.text, now: _now);
      // A dismissal belongs to the phrase that was on screen when it was
      // dismissed. Once that phrase is gone from the text, the dismissal is
      // gone too, so re-typing it brings the chip back rather than leaving a
      // silent hole (#104, criterion 2).
      for (final kind in QuickAddFactKind.values) {
        final dismissed = _dismissed[kind];
        if (dismissed == null) continue;
        final fact = _parse.factOf(kind);
        if (fact == null || fact.sourceText != dismissed) {
          _dismissed.remove(kind);
        }
      }
    });
  }

  // ------------------------------------------------------------ chip values

  /// A value the user set by hand. Present means edited (and a null value
  /// means cleared); absent means the parser's value, if it found one.
  final Map<QuickAddFactKind, String?> _edited = {};
  RecurrenceRule? _editedRecurrence;
  bool _recurrenceEdited = false;

  /// The phrase a dismissed chip was showing. Re-typing the phrase brings the
  /// chip back: a dismissal belongs to that phrase, not to the fact for ever.
  final Map<QuickAddFactKind, String> _dismissed = {};

  bool _isDismissed(QuickAddFactKind kind, String spanText) =>
      _dismissed[kind] == spanText;

  String? get _dateValue {
    if (_edited.containsKey(QuickAddFactKind.date)) {
      return _edited[QuickAddFactKind.date];
    }
    final fact = _parse.factOf(QuickAddFactKind.date);
    if (fact == null || _isDismissed(QuickAddFactKind.date, fact.sourceText)) {
      return null;
    }
    return fact.date;
  }

  String? get _timeValue {
    if (_edited.containsKey(QuickAddFactKind.time)) {
      return _edited[QuickAddFactKind.time];
    }
    final fact = _parse.factOf(QuickAddFactKind.time);
    if (fact == null || _isDismissed(QuickAddFactKind.time, fact.sourceText)) {
      return null;
    }
    return fact.time;
  }

  RecurrenceRule? get _recurrenceValue {
    if (_recurrenceEdited) return _editedRecurrence;
    final fact = _parse.factOf(QuickAddFactKind.recurrence);
    if (fact == null ||
        _isDismissed(QuickAddFactKind.recurrence, fact.sourceText)) {
      return null;
    }
    return fact.recurrence;
  }

  String _dateLabel(String value) {
    final parts = value.split('-');
    if (parts.length != 3) return value;
    return '${parts[2]}/${parts[1]}/${parts[0]}';
  }

  /// What the chip reads: the phrase the user wrote while it is the parser's
  /// fact, and the value once he changed it.
  String? _chipLabel(QuickAddFactKind kind) {
    switch (kind) {
      case QuickAddFactKind.date:
        final value = _dateValue;
        if (value == null) return null;
        if (_edited.containsKey(kind)) return _dateLabel(value);
        return _parse.factOf(kind)?.sourceText ?? _dateLabel(value);
      case QuickAddFactKind.time:
        final value = _timeValue;
        if (value == null) return null;
        if (_edited.containsKey(kind)) return value;
        return _parse.factOf(kind)?.sourceText ?? value;
      case QuickAddFactKind.recurrence:
        final value = _recurrenceValue;
        if (value == null) return null;
        if (_recurrenceEdited) return RecurrenceService.label(value);
        return _parse.factOf(kind)?.sourceText ??
            RecurrenceService.label(value);
    }
  }

  void _dismiss(QuickAddFactKind kind) {
    HapticService.tap();
    setState(() {
      final fact = _parse.factOf(kind);
      // Remember the phrase that was dismissed, so re-typing it brings the
      // chip back rather than leaving a silent hole.
      _dismissed[kind] = fact?.sourceText ?? '__edited__';
      if (kind == QuickAddFactKind.recurrence) {
        _recurrenceEdited = false;
        _editedRecurrence = null;
      } else {
        _edited.remove(kind);
      }
    });
  }

  Future<void> _editDate() async {
    final current = _dateValue;
    final initial = current != null ? DateTime.tryParse(current) ?? _now : _now;
    HapticService.tap();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(_now.year - 2),
      lastDate: DateTime(_now.year + 10),
      helpText: 'تاريخ المهمة',
      cancelText: 'إلغاء',
      confirmText: 'اختيار',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _edited[QuickAddFactKind.date] =
          dateKeyOf(DateTime(picked.year, picked.month, picked.day));
      _dismissed.remove(QuickAddFactKind.date);
    });
  }

  Future<void> _editTime() async {
    final current = _timeValue;
    var initial = TimeOfDay(hour: _now.hour, minute: 0);
    if (current != null) {
      final parts = current.split(':');
      initial = TimeOfDay(
        hour: int.tryParse(parts.first) ?? _now.hour,
        minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
      );
    }
    HapticService.tap();
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: 'وقت المهمة',
      cancelText: 'إلغاء',
      confirmText: 'اختيار',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _edited[QuickAddFactKind.time] =
          '${picked.hour.toString().padLeft(2, '0')}:'
          '${picked.minute.toString().padLeft(2, '0')}';
      _dismissed.remove(QuickAddFactKind.time);
    });
  }

  Future<void> _editRecurrence() async {
    HapticService.tap();
    final choice = await showModalBottomSheet<({RecurrenceRule? rule})>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'التكرار',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
            for (final option in <RecurrenceRule>[
              RecurrenceRule.daily,
              RecurrenceRule.weekly([
                DateTime(_now.year, _now.month, _now.day).weekday,
              ]),
              RecurrenceRule.everyNDays(14),
              RecurrenceRule.monthly(DateTime(_now.year, _now.month, _now.day).day),
              // A month interval is its own shape, so it needs its own option
              // (#122): typing «كل شهرين» is not the only way in.
              RecurrenceRule.everyNMonths(2),
            ])
              ListTile(
                title: Text(RecurrenceService.label(option)),
                onTap: () => Navigator.of(sheetCtx).pop((rule: option)),
              ),
            ListTile(
              title: const Text('بدون تكرار'),
              onTap: () => Navigator.of(sheetCtx).pop((rule: null)),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    setState(() {
      _recurrenceEdited = true;
      _editedRecurrence = choice.rule;
      _dismissed[QuickAddFactKind.recurrence] = '__edited__';
    });
  }

  // ------------------------------------------------------------------- save

  Future<void> _save() async {
    final title = _parse.cleanTitle;
    if (title.isEmpty) {
      // The sheet refuses rather than creating an unnamed task.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب اسم المهمة الأول')),
      );
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        QuickAddDraft(
          title: title,
          goalId: _goalId,
          date: _dateValue,
          time: _timeValue,
          recurrence: _recurrenceValue,
        ),
      );
      if (mounted) Navigator.of(context).maybePop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ------------------------------------------------------------------ voice

  Future<void> _initSpeech() async {
    try {
      final speech = _speech ??= stt.SpeechToText();
      final ok = await speech.initialize(
        onStatus: (status) {
          if ((status == 'done' || status == 'notListening') && mounted) {
            setState(() => _isListening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _isListening = false);
        },
      );
      if (mounted) setState(() => _speechAvailable = ok);
    } catch (_) {
      if (mounted) setState(() => _speechAvailable = false);
    }
  }

  Future<void> _toggleListening() async {
    final speech = _speech;
    if (speech == null) return;
    if (_isListening) {
      await speech.stop();
      if (mounted) setState(() => _isListening = false);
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
    final existing = _controller.text.trim();
    setState(() => _isListening = true);
    // The transcript lands in the same field, so it goes through the same
    // parser and the same chips: there is no second path for voice.
    await speech.listen(
      localeId: 'ar_EG',
      onResult: (result) {
        final spoken = result.recognizedWords.trim();
        if (spoken.isEmpty || !mounted) return;
        _controller.text = existing.isEmpty ? spoken : '$existing $spoken';
        _controller.selection = TextSelection.fromPosition(
          TextPosition(offset: _controller.text.length),
        );
        _reparse();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final chips = <Widget>[
      for (final kind in const [
        QuickAddFactKind.date,
        QuickAddFactKind.time,
        QuickAddFactKind.recurrence,
      ])
        if (_chipLabel(kind) != null)
          InputChip(
            key: ValueKey('quick-add-chip-${kind.name}'),
            label: Text(_chipLabel(kind)!),
            onPressed: switch (kind) {
              QuickAddFactKind.date => _editDate,
              QuickAddFactKind.time => _editTime,
              QuickAddFactKind.recurrence => _editRecurrence,
            },
            onDeleted: () => _dismiss(kind),
            deleteIcon: const Icon(Icons.close, size: 16),
            visualDensity: VisualDensity.compact,
          ),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'إضافة سريعة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'اكتب المهمة زي ما بتتكلم: «مراجعة الفصل التاني بكرة 5 العصر»',
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('quick-add-field'),
                controller: _controller,
                autofocus: true,
                onChanged: (_) => _reparse(),
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  hintText: 'مهمة جديدة...',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: _supportsVoice
                      ? IconButton(
                          tooltip: 'إدخال صوتي',
                          onPressed: _toggleListening,
                          icon: Icon(
                            _isListening ? Icons.mic : Icons.mic_none,
                            color: _isListening ? cs.error : null,
                          ),
                        )
                      : null,
                ),
              ),
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 8),
                // The live preview: nothing has to be saved for these to show.
                Wrap(
                  key: const ValueKey('quick-add-chips'),
                  spacing: 6,
                  runSpacing: 6,
                  children: chips,
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                key: const ValueKey('quick-add-goal'),
                isExpanded: true,
                value: widget.goals.any((g) => g.id == _goalId) ? _goalId : null,
                decoration: const InputDecoration(
                  labelText: 'الهدف',
                  border: OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: Icon(Icons.flag_rounded, size: 18),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('بدون هدف (صندوق الوارد)'),
                  ),
                  ...widget.goals.map(
                    (g) => DropdownMenuItem<String?>(
                      value: g.id,
                      child: Text(g.title, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _goalId = value),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const ValueKey('quick-add-save'),
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.add_task_rounded, size: 18),
                label: const Text('أضف المهمة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the quick add as a bottom sheet on a phone and a centred dialog on
/// the desktop shell, the same way every other sheet in the app opens.
Future<void> showQuickAddSheet({
  required BuildContext context,
  required List<Goal> goals,
  required Future<void> Function(QuickAddDraft draft) onSave,
  String? initialGoalId,
  DateTime? now,
  bool enableVoice = true,
}) {
  return showAdaptiveModal<void>(
    context: context,
    desktopMaxWidth: SaatyDialogWidth.checkin,
    builder: (_) => QuickAddSheet(
      goals: goals,
      onSave: onSave,
      initialGoalId: initialGoalId,
      now: now,
      enableVoice: enableVoice,
    ),
  );
}

/// `YYYY-MM-DD`, the same key the rest of the app stores dates as.
String dateKeyOf(DateTime day) => formatDateKey(day);
