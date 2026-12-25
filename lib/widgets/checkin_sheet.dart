import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../models/app_models.dart';
import '../platform/platform.dart';
import 'saaty_lottie.dart';
import '../services/ai_autopilot_service.dart';
import '../services/app_log.dart';
import '../services/haptic_service.dart';
import '../services/taxonomy_service.dart';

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
  static const _moods = ['🔥', '😊', '😐', '😴'];

  late int _hour;
  late String _category;
  String? _mood;
  String? _goalId;
  late TextEditingController _textController;

  List<CategoryDef> _categories = List.of(TaxonomyService.defaultCategories);
  List<TagDef> _tags = List.of(TaxonomyService.defaultTags);
  bool _editingTaxonomy = false;

  stt.SpeechToText? _speech;
  bool _isListening = false;
  bool _speechAvailable = false;
  bool _autoClassified = false;

  bool get _supportsVoice =>
      AppDependencies.current.capabilities.supportsVoiceDictation;

  @override
  void initState() {
    super.initState();
    _hour = widget.existingEntry?.hour ?? widget.initialHour;
    _category = widget.existingEntry?.category ?? 'عمل';
    _mood = widget.existingEntry?.mood;
    _goalId = widget.existingEntry?.goalId ?? widget.prefillGoalId;
    _textController = TextEditingController(
      text: widget.existingEntry?.text ?? widget.prefillText ?? '',
    );
    if (_supportsVoice) {
      _initSpeech();
    }
    _loadTaxonomy();
  }

  Future<void> _loadTaxonomy() async {
    final cats = await TaxonomyService.loadCategories();
    final tags = await TaxonomyService.loadTags(cats);
    if (!mounted) return;
    setState(() {
      _categories = cats;
      _tags = tags;
      if (!_categories.any((c) => c.name == _category) &&
          _categories.isNotEmpty) {
        _category = _categories.first.name;
      }
    });
  }

  Future<void> _persistCategories() =>
      TaxonomyService.saveCategories(_categories);

  Future<void> _persistTags() => TaxonomyService.saveTags(_tags);

  Future<void> _addCategory() async {
    final result = await showDialog<({String name, String emoji, int color})>(
      context: context,
      builder: (_) => const _AddCategoryDialog(),
    );
    if (result == null || !mounted) return;
    if (result.name.isEmpty) return;
    if (_categories.any((c) => c.name == result.name)) {
      setState(() => _category = result.name);
      return;
    }
    final def = CategoryDef(
      name: result.name,
      emoji: result.emoji,
      colorValue: result.color,
    );
    setState(() {
      _categories = [..._categories, def];
      _category = result.name;
    });
    await _persistCategories();
  }

  Future<void> _confirmDeleteCategory(CategoryDef cat) async {
    if (_categories.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لازم يتبقى تصنيف واحد على الأقل')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('حذف تصنيف؟'),
        content: Text('هل عايز تحذف تصنيف «${cat.name}»؟ التسجيلات القديمة مش هتتأثر.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _categories = _categories.where((c) => c.name != cat.name).toList();
      if (_category == cat.name) _category = _categories.first.name;
    });
    await _persistCategories();
  }

  Future<void> _addTag() async {
    final result = await showDialog<({String label, String category})>(
      context: context,
      builder: (_) => _AddTagDialog(
        categories: _categories,
        initialCategory: _category,
      ),
    );
    if (result == null || !mounted) return;
    if (result.label.isEmpty) return;
    if (_tags.any((t) => t.label == result.label)) return;
    setState(
      () => _tags = [
        ..._tags,
        TagDef(label: result.label, category: result.category),
      ],
    );
    await _persistTags();
  }

  Future<void> _confirmDeleteTag(TagDef tag) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('حذف تاج؟'),
        content: Text('هل عايز تحذف «${tag.label}» من التاجات السريعة؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _tags = _tags.where((t) => t.label != tag.label).toList());
    await _persistTags();
  }

  Future<void> _initSpeech() async {
    try {
      final speech = _speech ??= stt.SpeechToText();
      final ok = await speech.initialize(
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
    final speech = _speech;
    if (speech == null) return;
    if (_isListening) {
      await speech.stop();
      if (!mounted) return;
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
    await speech.listen(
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
    _speech?.stop();
    _textController.dispose();
    super.dispose();
  }

  void _submit() {
    final txt = _textController.text.trim();
    if (txt.isEmpty) return;
    HapticService.medium();
    final entry = JournalEntry(
      id: widget.existingEntry?.id ??
          'e_${DateTime.now().millisecondsSinceEpoch}',
      date: widget.existingEntry?.date ?? widget.dateKey,
      hour: _hour,
      text: txt,
      category: _category,
      mood: _mood,
      observedAt: DateTime.now().millisecondsSinceEpoch,
      goalId: _goalId,
      syncedToCalendar: widget.existingEntry?.syncedToCalendar ?? false,
      calendarEventId: widget.existingEntry?.calendarEventId,
    );
    widget.onSave(entry);
    Navigator.of(context).pop();
  }

  /// The one thing a user can lose here is text they already typed. On
  /// desktop the close button asks before it drops the entry; on mobile the
  /// swipe-away sheet has always been the way out and stays one tap.
  Future<void> _requestClose() async {
    final navigator = Navigator.of(context);
    final typed = _textController.text.trim();
    if (typed.isEmpty || !AppDependencies.current.capabilities.isDesktop) {
      navigator.pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('إغلاق بدون حفظ؟'),
        content: const Text('اللي كتبته في السجل هيتلغي. تحب تكمل الكتابة؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('أكمل'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
    if (discard == true) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    // An entry is filed under the day it happened, which is not always today:
    // a session that started at 23:40 and a 23:00 reminder both land on
    // yesterday when they are saved just after midnight. Say so, instead of
    // filing it silently under another day.
    final entryDayKey = widget.existingEntry?.date ?? widget.dateKey;
    final dayLabel = entryDayKey == formatDateKey(DateTime.now())
        ? null
        : formatDayKeyArabic(entryDayKey);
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
                  tooltip: 'إغلاق',
                  onPressed: _requestClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (dayLabel != null) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: cs.primary.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.event_outlined, size: 16, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'التسجيل على $dayLabel',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            DropdownButtonFormField<int>(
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
                if (v != null) {
                  HapticService.select();
                  setState(() => _hour = v);
                }
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'التصنيف',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _editingTaxonomy = !_editingTaxonomy),
                  icon: Icon(
                    _editingTaxonomy ? Icons.done : Icons.edit_outlined,
                    size: 16,
                  ),
                  label: Text(_editingTaxonomy ? 'تم' : 'إدارة'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
            if (_editingTaxonomy)
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Text(
                  'اضغط على × لحذف أي تصنيف أو تاج (مع تأكيد).',
                  style: TextStyle(fontSize: 11),
                ),
              ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ..._categories.map((c) {
                  final selected = _category == c.name;
                  final color = Color(c.colorValue);
                  return InputChip(
                    label: Text('${c.emoji} ${c.name}'),
                    selected: selected,
                    selectedColor: color.withOpacity(0.18),
                    onPressed: () {
                      HapticService.tap();
                      setState(() => _category = c.name);
                    },
                    deleteButtonTooltipMessage: 'حذف التصنيف',
                    onDeleted: _editingTaxonomy
                        ? () => _confirmDeleteCategory(c)
                        : null,
                  );
                }),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: const Text('تصنيف جديد'),
                  onPressed: _addCategory,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'تاجات سريعة (اضغط للإضافة)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ..._tags.map((tag) {
                  return InputChip(
                    label: Text(tag.label, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    deleteButtonTooltipMessage: 'حذف التاج',
                    onPressed: () {
                      HapticService.tap();
                      setState(() {
                        final cur = _textController.text.trim();
                        _textController.text =
                            cur.isEmpty ? tag.label : '$cur • ${tag.label}';
                        if (_categories.any((c) => c.name == tag.category)) {
                          _category = tag.category;
                        }
                        if (tag.category == 'تشتت') _mood = '😐';
                      });
                    },
                    onDeleted:
                        _editingTaxonomy ? () => _confirmDeleteTag(tag) : null,
                  );
                }),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: const Text('تاج جديد'),
                  onPressed: _addTag,
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _textController,
              onChanged: (val) {
                if (widget.existingEntry != null || val.trim().length < 5) return;
                final auto = AiAutoPilotService.classifyText(val, widget.goals);
                setState(() {
                  // Never replace the user's own choice with "not classified":
                  // that value is for entries nobody categorised at all.
                  if (auto.category != TaxonomyService.uncategorized &&
                      _categories.any((c) => c.name == auto.category)) {
                    _category = auto.category;
                  }
                  if (auto.mood != null) _mood = auto.mood;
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
                    : (_supportsVoice
                        ? 'اكتب أو سجّل صوتياً ما أنجزته'
                        : 'اكتب ما أنجزته'),
                hintText: 'مثلاً: أنهيت جزء من المشروع أو ذاكرت فصل جديد...',
                border: const OutlineInputBorder(),
                suffixIcon: _supportsVoice
                    ? IconButton(
                        tooltip: _isListening ? 'إيقاف التسجيل' : 'تسجيل صوتي',
                        onPressed: _toggleListening,
                        icon: Icon(
                          _isListening ? Icons.mic : Icons.mic_none,
                          color: _isListening ? Colors.red : null,
                        ),
                      )
                    : null,
              ),
            ),
            if (_autoClassified)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '✨ تم التصنيف التلقائي ($_category${_mood == null ? '' : ' • $_mood'}) — يمكنك التعديل يدوياً',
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
              onChanged: (v) {
                HapticService.select();
                setState(() => _goalId = v);
              },
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'مستوى التركيز (اختياري):',
                  style: TextStyle(fontSize: 13),
                ),
                Row(
                  children: _moods.map((m) {
                    final selected = m == _mood;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        key: ValueKey('mood_chip_${_moods.indexOf(m)}'),
                        label: Text(m, style: const TextStyle(fontSize: 18)),
                        selected: selected,
                        onSelected: (_) {
                          HapticService.tap();
                          // Tapping the chosen mood again clears it: skipping
                          // is a real path, one tap, with no nag.
                          setState(() => _mood = selected ? null : m);
                        },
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

class _AddCategoryDialog extends StatefulWidget {
  const _AddCategoryDialog();

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  String _emoji = TaxonomyService.emojiChoices.first;
  int _color = TaxonomyService.colorChoices.first;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تصنيف جديد'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'اسم التصنيف',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            const Center(
              child: SaatyLottie(
                assetName: 'mascot_listening.json',
                size: 62,
                moodOverride: SaatyMood.listening,
                interactive: true,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'الأيقونة',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: TaxonomyService.emojiChoices.map((e) {
                return ChoiceChip(
                  label: Text(e, style: const TextStyle(fontSize: 16)),
                  selected: _emoji == e,
                  onSelected: (_) => setState(() => _emoji = e),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            const Text(
              'اللون',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: TaxonomyService.colorChoices.map((c) {
                return GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _color == c ? Colors.black87 : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            name: _nameCtrl.text.trim(),
            emoji: _emoji,
            color: _color,
          )),
          child: const Text('إضافة'),
        ),
      ],
    );
  }
}

class _AddTagDialog extends StatefulWidget {
  const _AddTagDialog({
    required this.categories,
    required this.initialCategory,
  });

  final List<CategoryDef> categories;
  final String initialCategory;

  @override
  State<_AddTagDialog> createState() => _AddTagDialogState();
}

class _AddTagDialogState extends State<_AddTagDialog> {
  final TextEditingController _labelCtrl = TextEditingController();
  late String _cat;

  @override
  void initState() {
    super.initState();
    _cat = widget.initialCategory;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تاج جديد'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _labelCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'نص التاج (مثلاً: مراجعة 📝)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: widget.categories.any((c) => c.name == _cat)
                ? _cat
                : widget.categories.first.name,
            decoration: const InputDecoration(
              labelText: 'التصنيف المرتبط',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: widget.categories
                .map((c) => DropdownMenuItem(value: c.name, child: Text(c.name)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _cat = v);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            label: _labelCtrl.text.trim(),
            category: _cat,
          )),
          child: const Text('إضافة'),
        ),
      ],
    );
  }
}
