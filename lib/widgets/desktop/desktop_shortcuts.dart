import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One in-window shortcut: its keys, what it does, and the words the UI shows.
///
/// [saatyShortcuts] is the single source of truth. [DesktopShortcutHost] binds
/// exactly this list and the Settings reference renders exactly this list, so a
/// shortcut cannot be live without being discoverable (#32).
@immutable
class SaatyShortcut {
  const SaatyShortcut({
    required this.id,
    required this.activator,
    required this.label,
    required this.description,
  });

  /// Stable id: the host maps it to an action, the reference groups by it.
  final String id;

  /// The keys that trigger it. Repeats are off everywhere: holding Space must
  /// not toggle the timer ten times a second.
  final SingleActivator activator;

  /// The keys as the user reads them, e.g. `Ctrl + N`.
  final String label;

  /// One line of Arabic saying what it does.
  final String description;
}

/// Every shortcut the shell binds, in the order the reference shows them.
const List<SaatyShortcut> saatyShortcuts = <SaatyShortcut>[
  SaatyShortcut(
    id: 'startPause',
    activator: SingleActivator(LogicalKeyboardKey.space, includeRepeats: false),
    label: 'Space',
    description: 'بدء أو إيقاف البومودورو',
  ),
  SaatyShortcut(
    id: 'quickCheckin',
    activator: SingleActivator(
      LogicalKeyboardKey.keyN,
      control: true,
      includeRepeats: false,
    ),
    label: 'Ctrl + N',
    description: 'تسجيل سريع للساعة الحالية',
  ),
  SaatyShortcut(
    id: 'miniMode',
    activator: SingleActivator(
      LogicalKeyboardKey.keyM,
      control: true,
      includeRepeats: false,
    ),
    label: 'Ctrl + M',
    description: 'تبديل وضع التصغير (Mini Mode)',
  ),
  SaatyShortcut(
    id: 'lockNow',
    activator: SingleActivator(
      LogicalKeyboardKey.keyL,
      control: true,
      includeRepeats: false,
    ),
    label: 'Ctrl + L',
    description: 'قفل التطبيق الآن',
  ),
  SaatyShortcut(
    id: 'settings',
    activator: SingleActivator(
      LogicalKeyboardKey.comma,
      control: true,
      includeRepeats: false,
    ),
    label: 'Ctrl + ,',
    description: 'فتح الإعدادات',
  ),
  SaatyShortcut(
    id: 'tab1',
    activator: SingleActivator(
      LogicalKeyboardKey.digit1,
      control: true,
      includeRepeats: false,
    ),
    label: 'Ctrl + 1',
    description: 'التبويب الأول',
  ),
  SaatyShortcut(
    id: 'tab2',
    activator: SingleActivator(
      LogicalKeyboardKey.digit2,
      control: true,
      includeRepeats: false,
    ),
    label: 'Ctrl + 2',
    description: 'التبويب الثاني',
  ),
  SaatyShortcut(
    id: 'tab3',
    activator: SingleActivator(
      LogicalKeyboardKey.digit3,
      control: true,
      includeRepeats: false,
    ),
    label: 'Ctrl + 3',
    description: 'التبويب الثالث',
  ),
  SaatyShortcut(
    id: 'tab4',
    activator: SingleActivator(
      LogicalKeyboardKey.digit4,
      control: true,
      includeRepeats: false,
    ),
    label: 'Ctrl + 4',
    description: 'التبويب الرابع',
  ),
  SaatyShortcut(
    id: 'tab5',
    activator: SingleActivator(
      LogicalKeyboardKey.digit5,
      control: true,
      includeRepeats: false,
    ),
    label: 'Ctrl + 5',
    description: 'التبويب الخامس',
  ),
  SaatyShortcut(
    id: 'escape',
    activator: SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false),
    label: 'Esc',
    description: 'إغلاق النافذة أو الخروج من وضع السينما',
  ),
];

/// True while a text field owns the keyboard.
///
/// Space is a character before it is a command, and the shell must never take
/// it (or any other chord) from a field the user is typing in (#32).
bool saatyTextInputHasFocus() {
  final focus = FocusManager.instance.primaryFocus;
  if (focus == null) return false;
  if (focus.context?.widget is EditableText) return true;
  var editing = false;
  focus.context?.visitAncestorElements((element) {
    if (element.widget is EditableText) {
      editing = true;
      return false;
    }
    return true;
  });
  return editing;
}

/// Binds the in-window shortcuts around the desktop shell.
///
/// A null callback leaves its shortcut unbound, so a disabled action (a lock
/// with no PIN set, a check-in with the journal module off) is genuinely not
/// listening rather than silently doing nothing.
class DesktopShortcutHost extends StatelessWidget {
  const DesktopShortcutHost({
    super.key,
    required this.child,
    this.enabled = true,
    this.onStartPause,
    this.onQuickCheckin,
    this.onToggleMiniMode,
    this.onLockNow,
    this.onOpenSettings,
    this.onSelectTab,
    this.onEscape,
  });

  final Widget child;

  /// False while the app is locked: no shortcut may run behind the PIN screen.
  final bool enabled;

  final VoidCallback? onStartPause;
  final VoidCallback? onQuickCheckin;
  final VoidCallback? onToggleMiniMode;
  final VoidCallback? onLockNow;
  final VoidCallback? onOpenSettings;

  /// Zero-based index into the visible tabs.
  final ValueChanged<int>? onSelectTab;
  final VoidCallback? onEscape;

  /// Runs [action] only when no text field has the keyboard.
  ///
  /// This is for bare keys only. A chord with a modifier is a command, not
  /// typing, so the Ctrl shortcuts are deliberately not wrapped in it: a user
  /// who clicked into a note keeps Ctrl+N and Ctrl+L (decided 25 Dec).
  VoidCallback? _guarded(VoidCallback? action) {
    if (action == null) return null;
    return () {
      if (saatyTextInputHasFocus()) return;
      action();
    };
  }

  VoidCallback? _actionFor(String id) {
    if (id.startsWith('tab')) {
      final oneBased = int.tryParse(id.substring(3));
      if (oneBased == null || onSelectTab == null) return null;
      final index = oneBased - 1;
      return () => onSelectTab!(index);
    }
    return switch (id) {
      // Space is a character before it is a command.
      'startPause' => _guarded(onStartPause),
      'quickCheckin' => onQuickCheckin,
      'miniMode' => onToggleMiniMode,
      'lockNow' => onLockNow,
      'settings' => onOpenSettings,
      // Esc is the way out of a field, not a character.
      'escape' => onEscape,
      _ => null,
    };
  }

  Map<ShortcutActivator, VoidCallback> _bindings() {
    final bindings = <ShortcutActivator, VoidCallback>{};
    for (final shortcut in saatyShortcuts) {
      final action = _actionFor(shortcut.id);
      if (action != null) bindings[shortcut.activator] = action;
    }
    return bindings;
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return CallbackShortcuts(
      bindings: _bindings(),
      child: Focus(autofocus: true, child: child),
    );
  }
}
