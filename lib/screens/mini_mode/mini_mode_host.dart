import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../platform/app_dependencies.dart';
import '../../platform/desktop/desktop_shell_policy.dart';
import '../../services/pomodoro_service.dart';
import '../../services/taxonomy_service.dart';
import '../../state/app_controller.dart';
import 'mini_mode_view.dart';

/// Holds Mini Mode over the single window.
///
/// The Full Mode tree is not thrown away when Mini Mode opens: it stays mounted
/// at its full size, laid out behind the mini surface and taking no input. That
/// is deliberate. The session clock lives in the home screen until #71 moves it
/// into `TimerSessionController`, so disposing the shell here would stop the
/// countdown the mini surface is supposed to show. It also means going back to
/// Full Mode is instant: no rebuild, no re-read of the rows, no lost scroll
/// position.
class MiniModeHost extends StatelessWidget {
  const MiniModeHost({
    super.key,
    required this.controller,
    required this.fullShell,
  });

  final AppController controller;
  final Widget fullShell;

  static String phaseLabel(PomodoroPhase phase) => switch (phase) {
    PomodoroPhase.focus => 'تركيز',
    PomodoroPhase.shortBreak => 'راحة قصيرة',
    PomodoroPhase.longBreak => 'راحة طويلة',
  };

  /// The text of the last slot already logged today, for the repeat chip.
  String? _lastHourText() {
    final c = controller;
    final now = DateTime.now();
    final today = formatDateKey(now);
    final slot = slotStartForHour(
      now.hour,
      c.settings.startHour,
      c.settings.checkinIntervalHours,
    );
    JournalEntry? best;
    for (final entry in c.entries) {
      if (entry.date != today || entry.hour >= slot) continue;
      if (best == null || entry.hour > best.hour) best = entry;
    }
    final text = best?.text.trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  void _saveCheckin(String text, String? mood) {
    final c = controller;
    final now = DateTime.now();
    final entry = JournalEntry(
      id: 'e_${now.millisecondsSinceEpoch}',
      date: formatDateKey(now),
      hour: slotStartForHour(
        now.hour,
        c.settings.startHour,
        c.settings.checkinIntervalHours,
      ),
      text: text.trim(),
      category: TaxonomyService.uncategorized,
      mood: mood,
      observedAt: now.millisecondsSinceEpoch,
    );
    c.saveEntry(entry);
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (!c.miniModeActive) return fullShell;
    final timer = c.timer.timer;
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          width: DesktopShellPolicy.defaultWidth,
          height: DesktopShellPolicy.defaultHeight,
          child: IgnorePointer(
            child: ExcludeSemantics(child: fullShell),
          ),
        ),
        // The mini window has no title bar and the full shell behind it is
        // inert, so this gesture is the only thing that can move it (#164).
        // A tap still reaches the controls inside: a pan needs movement.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: (_) =>
                AppDependencies.current.miniMode.beginDrag(),
            onPanEnd: (_) => AppDependencies.current.miniMode.endDrag(),
            child: ValueListenableBuilder<int>(
            valueListenable: c.floatingTimerRemainingSec,
            builder: (context, liveRemaining, _) {
              final remaining = liveRemaining > 0
                  ? liveRemaining
                  : timer.remainingSec;
              return MiniModeView(
                pinHash: c.settings.pinHash,
                snapshot: MiniModeSnapshot(
                  style: c.miniModeStyle,
                  phaseLabel: c.timer.isYielded
                      ? 'تم النقل'
                      : (c.timer.isFollower
                            ? 'على جهاز آخر'
                            : phaseLabel(timer.phase)),
                  remainingSec: remaining,
                  totalSec: timer.sessionTotalSec,
                  running: c.timer.isYielded ? false : timer.running,
                  taskLabel: c.currentTask,
                  locked: c.lockActive && !c.unlocked,
                  pinned: c.miniModeAlwaysOnTop,
                  lastHourText: _lastHourText(),
                  rounds: c.settings.pomodoroRounds,
                ),
                onToggleTimer: c.togglePomodoroFromMiniMode,
                onExpand: () => c.exitMiniMode(),
                onClose: () => c.desktopShell.hideToTray(),
                onTogglePin: () => c.setMiniModeAlwaysOnTop(
                  !c.miniModeAlwaysOnTop,
                ),
                onSurfaceChanged: c.setMiniModeSurface,
                onSaveCheckin: _saveCheckin,
                onUnlock: c.markUnlocked,
              );
              },
            ),
          ),
        ),
      ],
    );
  }
}
