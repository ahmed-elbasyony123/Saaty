import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../platform/platform_capabilities.dart';
import '../../services/haptic_service.dart';
import '../../services/pomodoro_service.dart';
import '../../services/sound_service.dart';
import '../../widgets/saaty_lottie.dart';

/// Formats a second count as mm:ss for the cinema timer.
///
/// Past zero the session is in overtime, and the shared formatter renders that
/// as `+MM:SS` so this screen cannot disagree with the tray or the pill.
String formatSec(int totalSec) => PomodoroService.formatClock(totalSec);

/// Full-screen focus view: the cinema timer, its controls and the AOD switch.
class HomeCinemaView extends StatelessWidget {
  final int remainingSec;
  final PomodoroPhase phase;
  final bool running;
  final bool effectiveHardMode;
  final bool hardModeBroken;
  final bool oledAodMode;
  final int focusDoneInCycle;
  final int phaseTotalSec;
  final String taskText;
  final Goal? selectedGoal;
  final GoalMilestone? selectedMilestone;
  final AppSettings settings;
  final bool showClockAndBattery;
  final bool doubleTapToAmoled;
  final PlatformCapabilities caps;
  final Widget clockPill;
  final Widget aodView;
  final VoidCallback onToggleClockAndBattery;
  final ValueChanged<bool> onSetOledAodMode;
  final VoidCallback onNotifyFloatingTimer;
  final VoidCallback onRequestStopOrPause;
  final VoidCallback onOpenGoalMilestonePicker;

  /// True while a focus session is in progress, so the subtask can be finished
  /// and swapped without stopping the timer.
  final bool canSplitSession;

  /// Minutes this session has already banked on the subtask on screen.
  final int segmentMinutes;
  final VoidCallback onSwitchSubtask;
  final VoidCallback onCompleteSubtaskAndSwitch;
  final VoidCallback onReset;
  final VoidCallback onCancelSession;
  final VoidCallback onSaveSession;
  final VoidCallback? onMinimizeTimer;
  final bool isRemoteControlled;
  final Widget? crossDeviceBanner;
  final VoidCallback? onExitRemoteView;

  const HomeCinemaView({
    super.key,
    required this.remainingSec,
    required this.phase,
    required this.running,
    required this.effectiveHardMode,
    required this.hardModeBroken,
    required this.oledAodMode,
    required this.focusDoneInCycle,
    required this.phaseTotalSec,
    required this.taskText,
    required this.selectedGoal,
    required this.selectedMilestone,
    required this.settings,
    required this.showClockAndBattery,
    required this.doubleTapToAmoled,
    required this.caps,
    required this.clockPill,
    required this.aodView,
    required this.onToggleClockAndBattery,
    required this.onSetOledAodMode,
    required this.onNotifyFloatingTimer,
    required this.onRequestStopOrPause,
    required this.onOpenGoalMilestonePicker,
    required this.canSplitSession,
    required this.segmentMinutes,
    required this.onSwitchSubtask,
    required this.onCompleteSubtaskAndSwitch,
    required this.onReset,
    required this.onCancelSession,
    required this.onSaveSession,
    required this.onMinimizeTimer,
    this.isRemoteControlled = false,
    this.crossDeviceBanner,
    this.onExitRemoteView,
  });

  /// The subtask chip's text, with the minutes this session has already
  /// banked on that subtask so the split is visible while it happens.
  String get _subtaskLabel {
    final milestone = selectedMilestone;
    if (milestone != null) {
      return segmentMinutes > 0
          ? 'الخطوة: ${milestone.text} • $segmentMinutes د'
          : 'الخطوة: ${milestone.text}';
    }
    return selectedGoal != null ? 'اختر خطوة فرعية' : 'ربط بهدف وخطوة فرعية';
  }

  @override
  Widget build(BuildContext context) {
    if (oledAodMode) return aodView;
    const teal = Color(0xFF14B8A6);
    final total = phaseTotalSec;
    final progress = total > 0 ? (remainingSec / total).clamp(0.0, 1.0) : 0.0;
    final label = PomodoroService.phaseLabelArabic(phase);
    final task = taskText;
    return PopScope(
      canPop: !(effectiveHardMode && running && phase == PomodoroPhase.focus),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && effectiveHardMode && running) {
          SoundService.warning();
          HapticService.error();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '🔒 الوضع الصارم مفعّل — لا يمكنك الخروج قبل انتهاء الجلسة',
              ),
              duration: Duration(seconds: 2),
            ),
          );
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: doubleTapToAmoled && !oledAodMode
            ? () {
                HapticService.tap();
                onSetOledAodMode(true);
              }
            : null,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0B1120), Color(0xFF13223D), Color(0xFF0B1120)],
            ),
          ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: teal.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: teal.withOpacity(0.4)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.timer_rounded,
                                  color: teal,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (effectiveHardMode &&
                            phase == PomodoroPhase.focus) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (hardModeBroken
                                          ? Colors.amber
                                          : const Color(0xFFEF4444))
                                      .withOpacity(0.2),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color:
                                    (hardModeBroken
                                            ? Colors.amber
                                            : const Color(0xFFEF4444))
                                        .withOpacity(0.6),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  hardModeBroken
                                      ? Icons.warning_amber_rounded
                                      : Icons.lock_rounded,
                                  color: hardModeBroken
                                      ? Colors.amber
                                      : const Color(0xFFFCA5A5),
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  hardModeBroken ? 'تم كسر القفل' : 'صارم 🔒',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else if (effectiveHardMode &&
                            phase != PomodoroPhase.focus) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withOpacity(0.22),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: const Color(0xFF34D399).withOpacity(0.6),
                              ),
                            ),
                            child: const Text(
                              'الوضع الصارم مفكوك في الراحة 🔓',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                        const Spacer(),
                        IconButton(
                          tooltip: 'وضع OLED الدائم (شاشة سوداء موفّرة)',
                          onPressed: () {
                            HapticService.tap();
                            onSetOledAodMode(true);
                          },
                          icon: const Icon(
                            Icons.nights_stay_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ),
                        if (!(effectiveHardMode &&
                                phase == PomodoroPhase.focus) &&
                            onMinimizeTimer != null)
                          IconButton(
                            tooltip: 'تصغير للشريط العائم',
                            onPressed: () {
                              HapticService.tap();
                              onNotifyFloatingTimer();
                              onMinimizeTimer!();
                            },
                            icon: const Icon(
                              Icons.picture_in_picture_alt_rounded,
                              color: Colors.white70,
                              size: 20,
                            ),
                          ),
                        TextButton.icon(
                          onPressed: onCancelSession,
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                            size: 18,
                          ),
                          label: const Text(
                            'إنهاء الجلسة',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                    if (showClockAndBattery) ...[
                      const SizedBox(height: 8),
                      Center(child: clockPill),
                    ],
                    const Spacer(),
                    SaatyLottie(
                      assetName: phase == PomodoroPhase.shortBreak
                          ? 'mascot_coffee.json'
                          : phase == PomodoroPhase.longBreak
                          ? 'mascot_stretching.json'
                          : (running
                                ? (effectiveHardMode
                                      ? 'mascot_strict_guard.json'
                                      : 'mascot_focus_zen.json')
                                : 'mascot_welcome.json'),
                      size: 120,
                      animate: true,
                      interactive: true,
                      accessoryEmoji: settings.mascotAccessory,
                      fallbackIcon: Icons.timer_rounded,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'جولة ${(focusDoneInCycle + (phase == PomodoroPhase.focus ? 1 : 0)).clamp(1, settings.pomodoroRounds)} من ${settings.pomodoroRounds}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ...List.generate(settings.pomodoroRounds, (idx) {
                          final done = idx < focusDoneInCycle;
                          final active =
                              idx == focusDoneInCycle &&
                              phase == PomodoroPhase.focus;
                          return Container(
                            width: active ? 16 : 8,
                            height: 8,
                            margin: const EdgeInsets.symmetric(horizontal: 2.5),
                            decoration: BoxDecoration(
                              color: done
                                  ? const Color(0xFFFFC800)
                                  : (active ? teal : Colors.white24),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      selectedGoal?.title ??
                          (task.isEmpty ? 'ركّز على مهمتك الحالية' : task),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: canSplitSession
                                ? onSwitchSubtask
                                : onOpenGoalMilestonePicker,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.22),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.checklist_rounded,
                                    color: teal,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      _subtaskLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: Colors.white70,
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (canSplitSession && selectedMilestone != null) ...[
                          const SizedBox(width: 8),
                          TextButton.icon(
                            onPressed: onCompleteSubtaskAndSwitch,
                            icon: const Icon(
                              Icons.done_all_rounded,
                              color: teal,
                              size: 16,
                            ),
                            label: const Text(
                              'خلصتها',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              backgroundColor: teal.withOpacity(0.18),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: 240,
                      height: 240,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 10,
                            backgroundColor: Colors.white.withOpacity(0.08),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              teal,
                            ),
                          ),
                          Center(
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                formatSec(remainingSec),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 56,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (isRemoteControlled) ...[
                      if (crossDeviceBanner != null)
                        Theme(
                          data: ThemeData.dark(useMaterial3: true),
                          child: crossDeviceBanner!,
                        ),
                      if (onExitRemoteView != null) ...[
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: onExitRemoteView,
                          child: const Text(
                            'العودة للرئيسية',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ),
                      ],
                    ] else ...[
                      HomeCinemaControlsRow(
                        running: running,
                        onReset: onReset,
                        onRequestStopOrPause: onRequestStopOrPause,
                        onSaveSession: onSaveSession,
                      ),
                      if (crossDeviceBanner != null) ...[
                        const SizedBox(height: 12),
                        Theme(
                          data: ThemeData.dark(useMaterial3: true),
                          child: crossDeviceBanner!,
                        ),
                      ],
                    ],
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// The focus session's reset, pause/resume, and save controls.
class HomeCinemaControlsRow extends StatelessWidget {
  final bool running;
  final VoidCallback onReset;
  final VoidCallback onRequestStopOrPause;
  final VoidCallback onSaveSession;

  const HomeCinemaControlsRow({
    super.key,
    required this.running,
    required this.onReset,
    required this.onRequestStopOrPause,
    required this.onSaveSession,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the established spacing on regular widths, but reclaim 8px on
        // compact screens where the button row is just wider than its parent.
        final horizontalPadding = constraints.maxWidth < 380 ? 24.0 : 28.0;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.outlined(
              onPressed: onReset,
              icon: const Icon(Icons.refresh, color: Colors.white70),
              tooltip: 'إعادة ضبط',
              style: IconButton.styleFrom(
                side: BorderSide(color: Colors.white.withOpacity(0.25)),
              ),
            ),
            const SizedBox(width: 18),
            FilledButton.icon(
              onPressed: onRequestStopOrPause,
              icon: Icon(
                running ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(running ? 'إيقاف مؤقت' : 'متابعة'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF14B8A6),
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 14,
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 18),
            IconButton.outlined(
              onPressed: onSaveSession,
              icon: const Icon(
                Icons.bookmark_add_outlined,
                color: Colors.white70,
              ),
              tooltip: 'حفظ في الجورنال',
              style: IconButton.styleFrom(
                side: BorderSide(color: Colors.white.withOpacity(0.25)),
              ),
            ),
          ],
        );
      },
    );
  }
}
