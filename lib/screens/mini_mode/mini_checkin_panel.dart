import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The quick check-in inside Mini Mode.
///
/// The keys follow #11: `Enter` saves, `Shift+Enter` adds a line, `Esc` goes
/// back to the mini timer. The composing guard matters for Arabic: while the
/// IME is still composing a word, Enter picks a candidate instead of submitting,
/// and saving there would file half a word as the hour's entry.
class MiniCheckinPanel extends StatefulWidget {
  const MiniCheckinPanel({
    super.key,
    required this.compact,
    required this.onSave,
    required this.onCancel,
    required this.lastHourText,
    required this.mood,
    required this.onMoodChanged,
  });

  /// Card and pill are narrow; the dock has a little more room.
  final bool compact;
  final void Function(String text) onSave;
  final VoidCallback onCancel;
  final String? lastHourText;
  final String? mood;
  final ValueChanged<String?> onMoodChanged;

  static const List<String> moods = ['🔥', '😊', '😐', '😴'];

  @override
  State<MiniCheckinPanel> createState() => _MiniCheckinPanelState();
}

class _MiniCheckinPanelState extends State<MiniCheckinPanel> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _isComposing => _text.value.composing.isValid;

  void _submit() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    widget.onSave(text);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onCancel();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      // An IME candidate list owns Enter until the composition settles.
      if (_isComposing) return KeyEventResult.ignored;
      if (HardwareKeyboard.instance.isShiftPressed) {
        final value = _text.value;
        final selection = value.selection;
        if (selection.isValid) {
          final text = value.text.replaceRange(
            selection.start,
            selection.end,
            '\n',
          );
          _text.value = value.copyWith(
            text: text,
            selection: TextSelection.collapsed(offset: selection.start + 1),
            composing: TextRange.empty,
          );
        }
        return KeyEventResult.handled;
      }
      _submit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final compact = widget.compact;
    return Focus(
      onKeyEvent: _onKey,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, compact ? 8 : 12, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'سجّل الساعة',
                  style: TextStyle(
                    fontSize: compact ? 12 : 13,
                    fontWeight: FontWeight.w900,
                    color: cs.onSurface,
                  ),
                ),
                const Spacer(),
                if (widget.lastHourText != null)
                  Flexible(
                    child: TextButton.icon(
                      onPressed: () {
                        final last = widget.lastHourText;
                        if (last != null) _text.text = last;
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.replay_rounded, size: 15),
                      label: Text(
                        '↻ تكرار آخر ساعة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: compact ? 10 : 11),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(height: compact ? 4 : 6),
            Expanded(
              child: ClipRect(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: TextStyle(fontSize: compact ? 12 : 13),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'إيه اللي عملته في الساعة دي؟',
                    hintStyle: TextStyle(fontSize: compact ? 11 : 12),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: compact ? 6 : 8),
            Row(
              children: [
                for (final m in MiniCheckinPanel.moods)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => widget.onMoodChanged(
                        widget.mood == m ? null : m,
                      ),
                      child: Container(
                        width: compact ? 26 : 30,
                        height: compact ? 26 : 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: widget.mood == m
                              ? cs.primary.withValues(alpha: 0.18)
                              : cs.surfaceContainerHighest.withValues(
                                  alpha: 0.5,
                                ),
                          border: Border.all(
                            color: widget.mood == m
                                ? cs.primary
                                : Colors.transparent,
                          ),
                        ),
                        child: Text(m, style: const TextStyle(fontSize: 14)),
                      ),
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: widget.onCancel,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('رجوع', style: TextStyle(fontSize: 11)),
                ),
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('حفظ', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
