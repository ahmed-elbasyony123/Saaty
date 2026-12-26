import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../platform/desktop_shell.dart';
import '../../services/pomodoro_service.dart';
import '../../services/security_service.dart';
import '../lock_screen.dart';
import 'mini_checkin_panel.dart';

/// Everything the Mini Mode surface draws, read from the shared session.
///
/// The surface renders this and nothing else: the countdown, the phase and the
/// running flag all come from the same [PomodoroTimer] Full Mode reads, so the
/// two can never disagree about the session.
class MiniModeSnapshot {
  const MiniModeSnapshot({
    required this.style,
    required this.phaseLabel,
    required this.remainingSec,
    required this.totalSec,
    required this.running,
    required this.taskLabel,
    required this.locked,
    required this.pinned,
    this.lastHourText,
    this.round = 1,
    this.rounds = 4,
  });

  final MiniModeStyle style;
  final String phaseLabel;
  final int remainingSec;
  final int totalSec;
  final bool running;

  /// Hidden while the app is PIN-locked: the task text is the private part.
  final String taskLabel;
  final bool locked;
  final bool pinned;
  final String? lastHourText;
  final int round;
  final int rounds;

  double get progress {
    if (totalSec <= 0) return 0;
    return ((totalSec - remainingSec) / totalSec).clamp(0.0, 1.0);
  }

  String get clock => PomodoroService.formatClock(remainingSec);
}

/// The single-window Mini Mode surface (#33).
///
/// It is drawn over the Full Mode tree, which stays mounted underneath, so the
/// session clock keeps running exactly as it does in Full Mode. Every control
/// here is a callback: the surface never starts a second timer.
class MiniModeView extends StatefulWidget {
  const MiniModeView({
    super.key,
    required this.snapshot,
    required this.onToggleTimer,
    required this.onExpand,
    required this.onClose,
    required this.onTogglePin,
    required this.onSurfaceChanged,
    required this.onSaveCheckin,
    required this.onUnlock,
    required this.pinHash,
  });

  final MiniModeSnapshot snapshot;
  final VoidCallback onToggleTimer;
  final VoidCallback onExpand;
  final VoidCallback onClose;
  final VoidCallback onTogglePin;
  final ValueChanged<MiniModeSurface> onSurfaceChanged;
  final void Function(String text, String? mood) onSaveCheckin;
  final VoidCallback onUnlock;
  final String pinHash;

  @override
  State<MiniModeView> createState() => _MiniModeViewState();
}

class _MiniModeViewState extends State<MiniModeView> {
  MiniModeSurface _surface = MiniModeSurface.timer;
  String? _mood;

  @override
  void initState() {
    super.initState();
    if (widget.snapshot.locked) {
      _surface = MiniModeSurface.locked;
    }
  }

  @override
  void didUpdateWidget(covariant MiniModeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Locking the app while the check-in is open must not leave the private
    // panel on screen behind the lock.
    MiniModeSurface? next;
    if (widget.snapshot.locked && _surface != MiniModeSurface.locked) {
      next = MiniModeSurface.locked;
    } else if (!widget.snapshot.locked && _surface == MiniModeSurface.locked) {
      next = MiniModeSurface.timer;
    }
    if (next != null) {
      _surface = next;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onSurfaceChanged(_surface);
      });
    }
  }

  void _goTo(MiniModeSurface surface) {
    if (_surface == surface) return;
    setState(() => _surface = surface);
    widget.onSurfaceChanged(surface);
  }

  void _openCheckin() {
    if (widget.snapshot.locked) {
      _goTo(MiniModeSurface.locked);
      return;
    }
    _goTo(MiniModeSurface.checkin);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final snap = widget.snapshot;
    final body = switch (_surface) {
      MiniModeSurface.locked => MiniPinGate(
        pinHash: widget.pinHash,
        onUnlocked: () {
          widget.onUnlock();
          _goTo(MiniModeSurface.timer);
        },
      ),
      MiniModeSurface.checkin => MiniCheckinPanel(
        compact: snap.style != MiniModeStyle.dock,
        lastHourText: snap.lastHourText,
        mood: _mood,
        onMoodChanged: (m) => setState(() => _mood = m),
        onCancel: () => _goTo(MiniModeSurface.timer),
        onSave: (text) {
          widget.onSaveCheckin(text, _mood);
          setState(() => _mood = null);
          _goTo(MiniModeSurface.timer);
        },
      ),
      MiniModeSurface.timer => switch (snap.style) {
        MiniModeStyle.card => _CardTimer(snapshot: snap, onOpenCheckin: _openCheckin),
        MiniModeStyle.pill => _PillTimer(snapshot: snap, onOpenCheckin: _openCheckin),
        MiniModeStyle.dock => _DockTimer(snapshot: snap, onOpenCheckin: _openCheckin),
      },
    };

    return Material(
      color: cs.surface,
      child: ClipRect(
        child: Column(
          children: [
            _MiniChrome(
              pinned: snap.pinned,
              onTogglePin: widget.onTogglePin,
              onExpand: widget.onExpand,
              onClose: widget.onClose,
              onToggleTimer: widget.onToggleTimer,
              running: snap.running,
              showPlay: _surface == MiniModeSurface.timer,
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// Pin, expand and close, plus the one control that is the same in every
/// layout: start or pause.
class _MiniChrome extends StatelessWidget {
  const _MiniChrome({
    required this.pinned,
    required this.onTogglePin,
    required this.onExpand,
    required this.onClose,
    required this.onToggleTimer,
    required this.running,
    required this.showPlay,
  });

  final bool pinned;
  final VoidCallback onTogglePin;
  final VoidCallback onExpand;
  final VoidCallback onClose;
  final VoidCallback onToggleTimer;
  final bool running;
  final bool showPlay;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget button({
      required IconData icon,
      required String tooltip,
      required VoidCallback onTap,
      Color? color,
    }) => IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      iconSize: 15,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 26, height: 24),
      color: color ?? cs.onSurfaceVariant,
      icon: Icon(icon),
    );
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          if (showPlay)
            button(
              icon: running
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              tooltip: running ? 'إيقاف مؤقت' : 'متابعة',
              onTap: onToggleTimer,
              color: cs.primary,
            ),
          const Spacer(),
          button(
            icon: pinned
                ? Icons.push_pin_rounded
                : Icons.push_pin_outlined,
            tooltip: pinned ? 'إلغاء التثبيت فوق النوافذ' : 'تثبيت فوق النوافذ',
            onTap: onTogglePin,
          ),
          button(
            icon: Icons.open_in_full_rounded,
            tooltip: 'الرجوع للوضع الكامل',
            onTap: onExpand,
          ),
          button(
            icon: Icons.close_rounded,
            tooltip: 'إخفاء في شريط النظام',
            onTap: onClose,
          ),
        ],
      ),
    );
  }
}

class _CardTimer extends StatelessWidget {
  const _CardTimer({required this.snapshot, required this.onOpenCheckin});

  final MiniModeSnapshot snapshot;
  final VoidCallback onOpenCheckin;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final snap = snapshot;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            snap.phaseLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            snap.clock,
            style: TextStyle(
              fontSize: 44,
              height: 1.05,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: snap.progress,
              minHeight: 6,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < snap.rounds; i++)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < snap.round
                        ? cs.primary
                        : cs.surfaceContainerHighest,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (!snap.locked)
            Flexible(
              child: Text(
                snap.taskLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onOpenCheckin,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              icon: const Icon(Icons.edit_note_rounded, size: 16),
              label: const Text('سجّل الساعة', style: TextStyle(fontSize: 11)),
            ),
          ),
        ],
      ),
    );
  }
}

class _PillTimer extends StatelessWidget {
  const _PillTimer({required this.snapshot, required this.onOpenCheckin});

  final MiniModeSnapshot snapshot;
  final VoidCallback onOpenCheckin;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final snap = snapshot;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 8, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              snap.clock,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: cs.primary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  snap.phaseLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                Text(
                  snap.locked ? '•••' : snap.taskLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'سجّل الساعة',
            onPressed: onOpenCheckin,
            iconSize: 17,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.edit_note_rounded),
          ),
        ],
      ),
    );
  }
}

class _DockTimer extends StatelessWidget {
  const _DockTimer({required this.snapshot, required this.onOpenCheckin});

  final MiniModeSnapshot snapshot;
  final VoidCallback onOpenCheckin;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final snap = snapshot;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SizedBox(
                width: 150,
                height: 150,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 150,
                      height: 150,
                      child: CircularProgressIndicator(
                        value: snap.progress,
                        strokeWidth: 8,
                        backgroundColor: cs.surfaceContainerHighest,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          snap.clock,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                            color: cs.onSurface,
                          ),
                        ),
                        Text(
                          snap.phaseLabel,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Text(
            snap.locked ? '•••' : snap.taskLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpenCheckin,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  child: const Text(
                    'سجّل الساعة',
                    style: TextStyle(fontSize: 10),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton(
                  onPressed: snap.lastHourText == null ? null : onOpenCheckin,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  child: const Text(
                    '↻ تكرار آخر ساعة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The unclipped PIN keypad: 52×40 keys inside 304×372 (#33).
///
/// Digits, Backspace and Enter work from the physical keyboard too, and the
/// fourth digit unlocks, matching the Full Mode lock screen.
class MiniPinGate extends StatefulWidget {
  const MiniPinGate({
    super.key,
    required this.pinHash,
    required this.onUnlocked,
  });

  final String pinHash;
  final VoidCallback onUnlocked;

  @override
  State<MiniPinGate> createState() => _MiniPinGateState();
}

class _MiniPinGateState extends State<MiniPinGate> {
  String _entered = '';
  String? _error;

  void _digit(String d) {
    if (_entered.length >= 4) return;
    setState(() {
      _error = null;
      _entered += d;
    });
    if (_entered.length == 4) _verify();
  }

  void _backspace() {
    if (_entered.isEmpty) return;
    setState(() {
      _entered = _entered.substring(0, _entered.length - 1);
      _error = null;
    });
  }

  void _verify() {
    if (SecurityService.verifyPin(_entered, widget.pinHash)) {
      widget.onUnlocked();
      return;
    }
    setState(() {
      _error = 'رمز غير صحيح';
      _entered = '';
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final digit = LockScreen.digitFor(key);
    if (digit != null) {
      _digit(digit);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      if (_entered.length == 4) _verify();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget key(String label) => SizedBox(
      width: 52,
      height: 40,
      child: Material(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _digit(label),
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );

    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'ساعتي مقفول',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _error ?? 'أدخل رمز PIN المكوّن من 4 أرقام',
              style: TextStyle(
                fontSize: 10,
                color: _error != null ? cs.error : cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (i) {
                final filled = i < _entered.length;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled ? cs.primary : Colors.transparent,
                    border: Border.all(color: cs.primary, width: 2),
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
            ]) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final d in row)
                    Padding(
                      padding: const EdgeInsets.all(3),
                      child: key(d),
                    ),
                ],
              ),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.all(3),
                  child: SizedBox(
                    width: 52,
                    height: 40,
                    child: Material(
                      color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _backspace,
                        child: const Center(
                          child: Icon(Icons.backspace_outlined, size: 18),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(3),
                  child: key('0'),
                ),
                const SizedBox(width: 58, height: 46),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
