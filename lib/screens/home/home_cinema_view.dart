import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/haptic_service.dart';
import '../../services/pomodoro_service.dart';
import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';
import '../../widgets/saaty_flip_clock.dart';
import '../../widgets/saaty_horizon_backdrop.dart';
import '../../widgets/saaty_lottie.dart';
import 'focus_session_chrome.dart';
import 'home_flip_clock_view.dart';
import 'home_horizon_view.dart';

/// Formats a second count as mm:ss for the cinema timer.
///
/// Past zero the session is in overtime, and the shared formatter renders that
/// as `+MM:SS` so this screen cannot disagree with the tray or the pill.
String formatSec(int totalSec) => PomodoroService.formatClock(totalSec);

/// Full-screen focus view: the cinema timer, its controls and the AOD switch.
///
/// The surface follows the active [SaatyPalette] instead of painting its own
/// colours. It used to hard-code a navy gradient from before the theme system
/// existed, so on the light theme the shell around it stayed paper and the
/// session screen alone went navy - two palettes in one window. The AOD view
/// ([oledAodMode]) is the one deliberately black surface, and it is a separate
/// screen, not this one.
class HomeCinemaView extends StatelessWidget {
  final int remainingSec;
  final PomodoroPhase phase;
  final bool running;
  final bool effectiveHardMode;
  final bool hardModeBroken;
  final bool oledAodMode;
  final bool flipClockMode;
  final FlipClockTheme flipClockTheme;
  final bool horizonMode;
  final HorizonTheme horizonTheme;
  final int focusDoneInCycle;
  final int phaseTotalSec;
  final String taskText;
  final Goal? selectedGoal;
  final GoalMilestone? selectedMilestone;
  final AppSettings settings;
  final bool showClockAndBattery;
  final bool doubleTapToAmoled;
  final Widget clockPill;
  final Widget aodView;
  final ValueChanged<bool> onSetOledAodMode;
  final ValueChanged<bool>? onSetFlipClockMode;
  final ValueChanged<FlipClockTheme>? onSelectFlipClockTheme;
  final VoidCallback? onToggleFlipClockAmoled;
  final ValueChanged<bool>? onSetHorizonMode;
  final ValueChanged<HorizonTheme>? onSelectHorizonTheme;
  final FocusRotationMode rotationMode;
  final bool rotatedIsLandscape;
  final VoidCallback? onCycleRotation;
  final bool isDesktop;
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
  final VoidCallback onEndSession;

  /// Text of the end control: "إنهاء الجلسة" when ending banks the session,
  /// "إلغاء الجلسة" when it discards it (#169).
  final String endLabel;
  final VoidCallback onSaveSession;
  final VoidCallback? onMinimizeTimer;

  /// This device is following, or has yielded to, another device's session, so
  /// the timer is a mirror and the controls are replaced by the banner.
  final bool isRemoteControlled;
  final Widget? crossDeviceBanner;
  final VoidCallback? onExitRemoteView;

  /// Above this content width the timer owns the window: a large ring beside
  /// the mascot, the goal line above it, the controls pinned to the bottom.
  /// Below it the established single column stays exactly as it was.
  ///
  /// 720 rather than 900 so a 1024 tablet actually reaches it. The arithmetic
  /// for a 1024-wide window in the desktop shell: 1024 - 12 (left inset) - 12
  /// (right inset) - 240 (sidebar) - 24 (gutter) = 736 px of content, which is
  /// 16 px clear of the threshold. The wide body needs 150 (mascot) + 56 (gap)
  /// + 420 (largest ring) = 626 px inside its own 40 px horizontal padding, so
  /// 720 - 80 = 640 px clears that by 14. A Windows window stays single column
  /// until 720 + 300 = 1020, and the 800 px shell flip still lands at 512 px of
  /// content: unchanged, still compact, not cramped.
  static const double wideBreakpoint = 720;

  const HomeCinemaView({
    super.key,
    required this.remainingSec,
    required this.phase,
    required this.running,
    required this.effectiveHardMode,
    required this.hardModeBroken,
    required this.oledAodMode,
    this.flipClockMode = false,
    this.flipClockTheme = FlipClockTheme.app,
    this.horizonMode = false,
    this.horizonTheme = HorizonTheme.sageDawn,
    required this.focusDoneInCycle,
    required this.phaseTotalSec,
    required this.taskText,
    required this.selectedGoal,
    required this.selectedMilestone,
    required this.settings,
    required this.showClockAndBattery,
    required this.doubleTapToAmoled,
    required this.clockPill,
    required this.aodView,
    required this.onSetOledAodMode,
    this.onSetFlipClockMode,
    this.onSelectFlipClockTheme,
    this.onToggleFlipClockAmoled,
    this.onSetHorizonMode,
    this.onSelectHorizonTheme,
    this.rotationMode = FocusRotationMode.auto,
    this.rotatedIsLandscape = true,
    this.onCycleRotation,
    this.isDesktop = false,
    required this.onNotifyFloatingTimer,
    required this.onRequestStopOrPause,
    required this.onOpenGoalMilestonePicker,
    required this.canSplitSession,
    required this.segmentMinutes,
    required this.onSwitchSubtask,
    required this.onCompleteSubtaskAndSwitch,
    required this.onReset,
    required this.onEndSession,
    required this.endLabel,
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

  String get _mascotAsset => phase == PomodoroPhase.shortBreak
      ? 'mascot_coffee.json'
      : phase == PomodoroPhase.longBreak
      ? 'mascot_stretching.json'
      : (running
            ? (effectiveHardMode
                  ? 'mascot_strict_guard.json'
                  : 'mascot_focus_zen.json')
            : 'mascot_welcome.json');

  @override
  Widget build(BuildContext context) {
    if (oledAodMode) return aodView;
    if (horizonMode) {
      return HomeHorizonView(
        remainingSec: remainingSec,
        phase: phase,
        running: running,
        effectiveHardMode: effectiveHardMode,
        hardModeBroken: hardModeBroken,
        focusDoneInCycle: focusDoneInCycle,
        phaseTotalSec: phaseTotalSec,
        taskText: taskText,
        selectedGoal: selectedGoal,
        selectedMilestone: selectedMilestone,
        settings: settings,
        horizonTheme: horizonTheme,
        onSelectHorizonTheme: onSelectHorizonTheme ?? (_) {},
        onSwitchToFlipClock: () {
          onSetHorizonMode?.call(false);
          onSetFlipClockMode?.call(true);
        },
        onExitHorizonView: () => onSetHorizonMode?.call(false),
        onRequestStopOrPause: onRequestStopOrPause,
        onOpenGoalMilestonePicker: onOpenGoalMilestonePicker,
        canSplitSession: canSplitSession,
        segmentMinutes: segmentMinutes,
        onSwitchSubtask: onSwitchSubtask,
        onCompleteSubtaskAndSwitch: onCompleteSubtaskAndSwitch,
        onReset: onReset,
        onEndSession: onEndSession,
        endLabel: endLabel,
        onSaveSession: onSaveSession,
        onMinimizeTimer: onMinimizeTimer,
        onNotifyFloatingTimer: onNotifyFloatingTimer,
        isRemoteControlled: isRemoteControlled,
        crossDeviceBanner: crossDeviceBanner,
        onExitRemoteView: onExitRemoteView,
        isDesktop: isDesktop,
        rotationMode: rotationMode,
        rotatedIsLandscape: rotatedIsLandscape,
        onCycleRotation: onCycleRotation,
      );
    }
    if (flipClockMode) {
      return HomeFlipClockView(
        remainingSec: remainingSec,
        phase: phase,
        running: running,
        effectiveHardMode: effectiveHardMode,
        hardModeBroken: hardModeBroken,
        focusDoneInCycle: focusDoneInCycle,
        phaseTotalSec: phaseTotalSec,
        taskText: taskText,
        selectedGoal: selectedGoal,
        selectedMilestone: selectedMilestone,
        settings: settings,
        flipTheme: flipClockTheme,
        onSelectFlipTheme: onSelectFlipClockTheme ?? (_) {},
        onToggleAmoledTheme: onToggleFlipClockAmoled ?? () {},
        onExitFlipClock: () => onSetFlipClockMode?.call(false),
        onRequestStopOrPause: onRequestStopOrPause,
        onOpenGoalMilestonePicker: onOpenGoalMilestonePicker,
        canSplitSession: canSplitSession,
        segmentMinutes: segmentMinutes,
        onSwitchSubtask: onSwitchSubtask,
        onCompleteSubtaskAndSwitch: onCompleteSubtaskAndSwitch,
        onReset: onReset,
        onEndSession: onEndSession,
        endLabel: endLabel,
        onSaveSession: onSaveSession,
        onMinimizeTimer: onMinimizeTimer,
        onNotifyFloatingTimer: onNotifyFloatingTimer,
        isRemoteControlled: isRemoteControlled,
        crossDeviceBanner: crossDeviceBanner,
        onExitRemoteView: onExitRemoteView,
        isDesktop: isDesktop,
        rotationMode: rotationMode,
        rotatedIsLandscape: rotatedIsLandscape,
        onCycleRotation: onCycleRotation,
        onOpenHorizonView: onSetHorizonMode == null
            ? null
            : () {
                onSetFlipClockMode?.call(false);
                onSetHorizonMode!(true);
              },
      );
    }
    final palette = SaatyPaletteScope.paletteOf(context);
    final total = phaseTotalSec;
    final progress = total > 0 ? (remainingSec / total).clamp(0.0, 1.0) : 0.0;
    final label = PomodoroService.phaseLabelArabic(phase);
    final task = taskText;
    return HardModePopGuard(
      blockPop: effectiveHardMode && running && phase == PomodoroPhase.focus,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: doubleTapToAmoled && !oledAodMode
            ? () {
                HapticService.tap();
                onSetOledAodMode(true);
              }
            : null,
        child: Container(
          // One colour per version: the session canvas is the shell's canvas,
          // exactly. A gradient toward the card colour made the session read a
          // shade lighter than the chrome around it in both themes, which is
          // the same two-palettes problem in a quieter form.
          decoration: BoxDecoration(color: palette.canvas),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= wideBreakpoint;
                final narrow = constraints.maxWidth < 520;
                // The ring takes what the height can spare after the header,
                // the goal line and the controls, and stops growing at 420 so
                // a very tall window does not turn it into a full-screen dial.
                final ringSize = wide
                    ? math.min(
                        420.0,
                        math.max(240.0, constraints.maxHeight - 420),
                      )
                    : 240.0;
                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 900 : 440),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: wide ? 40 : 24,
                        vertical: 16,
                      ),
                      child: wide
                          ? _wideBody(
                              palette,
                              ringSize,
                              progress,
                              label,
                              task,
                              narrow: false,
                            )
                          : _compactBody(
                              palette,
                              ringSize,
                              progress,
                              label,
                              task,
                              narrow: narrow,
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// The established phone composition: one column, one ring, two spacers.
  Widget _compactBody(
    SaatyPalette palette,
    double ringSize,
    double progress,
    String label,
    String task, {
    required bool narrow,
  }) {
    return Column(
      children: [
        _header(palette, label, narrow: narrow),
        if (showClockAndBattery) ...[
          const SizedBox(height: 8),
          Center(child: clockPill),
        ],
        Expanded(
          child: LayoutBuilder(
            builder: (context, bodyConstraints) {
              final availH = bodyConstraints.maxHeight;
              // Reserve room for rounds, task title (up to 2 lines), subtask
              // chip (48dp tap target), and vertical spacing so the ring never
              // touches the pause button on compact phones or with a banner.
              const metaHeight = 156.0;
              final freeForHero = math.max(200.0, availH - metaHeight);
              final spacious = freeForHero >= 360;
              final mascotSize = spacious
                  ? 120.0
                  : (freeForHero * 0.28).clamp(64.0, 120.0);
              final ringGap = spacious ? 22.0 : 12.0;
              final fittedRingSize = math.min(
                ringSize,
                (freeForHero - mascotSize - ringGap).clamp(150.0, 240.0),
              );
              return Column(
                children: [
                  const Spacer(),
                  _mascot(mascotSize),
                  SizedBox(height: spacious ? 8 : 4),
                  _roundsRow(palette),
                  SizedBox(height: spacious ? 8 : 4),
                  _taskTitle(palette, task, wide: false),
                  SizedBox(height: spacious ? 8 : 2),
                  _subtaskRow(palette),
                  SizedBox(height: ringGap),
                  _timerRing(palette, fittedRingSize, progress),
                  const Spacer(),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        _footer(palette),
        const SizedBox(height: 16),
      ],
    );
  }

  /// The desktop composition: the timer owns the window. The ring scales with
  /// the height instead of sitting at 240 in the middle of a dead field, the
  /// mascot sits beside it rather than stacking above it, and the goal line and
  /// round dots read as supporting detail above the clock.
  Widget _wideBody(
    SaatyPalette palette,
    double ringSize,
    double progress,
    String label,
    String task, {
    required bool narrow,
  }) {
    return Column(
      children: [
        _header(palette, label, narrow: narrow),
        if (showClockAndBattery) ...[
          const SizedBox(height: 8),
          Center(child: clockPill),
        ],
        Expanded(
          child: LayoutBuilder(
            builder: (context, bodyConstraints) {
              // Reserve space for the round dots, task title, subtask chip and
              // gaps so the ring never collides with the controls below on
              // shorter landscape viewports (such as a tablet with a taskbar).
              const supportingHeight = 160.0;
              final compactGap = bodyConstraints.maxHeight < 430;
              final ringGap = compactGap ? 14.0 : 22.0;
              final fittedRingSize = math.min(
                ringSize,
                math.max(
                  150.0,
                  bodyConstraints.maxHeight - supportingHeight,
                ),
              );
              final clampedRing = bodyConstraints.maxHeight.isFinite
                  ? math.min(420.0, fittedRingSize)
                  : ringSize;
              return Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _mascot(compactGap ? 128 : 150),
                    const SizedBox(width: 56),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _roundsRow(palette),
                          SizedBox(height: compactGap ? 6 : 10),
                          _taskTitle(palette, task, wide: true),
                          SizedBox(height: compactGap ? 6 : 10),
                          _subtaskRow(palette),
                          SizedBox(height: ringGap),
                          _timerRing(palette, clampedRing, progress),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        _footer(palette),
        const SizedBox(height: 12),
      ],
    );
  }

  /// Controls while this device owns the session, the cross-device banner and
  /// the way back out while it does not.
  Widget _footer(SaatyPalette palette) {
    if (isRemoteControlled) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (crossDeviceBanner != null) crossDeviceBanner!,
          if (onExitRemoteView != null) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: onExitRemoteView,
              child: Text(
                'العودة للرئيسية',
                style: TextStyle(color: palette.inkSecondary),
              ),
            ),
          ],
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HomeCinemaControlsRow(
          running: running,
          onReset: onReset,
          onRequestStopOrPause: onRequestStopOrPause,
          onSaveSession: onSaveSession,
        ),
        if (crossDeviceBanner != null) ...[
          const SizedBox(height: 12),
          crossDeviceBanner!,
        ],
      ],
    );
  }

  Widget _mascot(double size) {
    return SaatyLottie(
      assetName: _mascotAsset,
      size: size,
      animate: true,
      interactive: true,
      accessoryEmoji: settings.mascotAccessory,
    );
  }

  /// Phase chip, hard-mode state, AOD, minimise and end-session, across the
  /// full width of the surface.
  Widget _header(SaatyPalette palette, String label, {required bool narrow}) {
    final accent = palette.accent;
    final compactPadding = narrow ? const EdgeInsets.all(4) : null;
    final compactConstraints = narrow
        ? const BoxConstraints(minWidth: 32, minHeight: 32)
        : null;
    final compactDensity = narrow ? VisualDensity.compact : null;
    final compactStyle = narrow
        ? IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            minimumSize: const Size(32, 32),
            padding: const EdgeInsets.all(4),
          )
        : null;
    final iconSize = narrow ? 18.0 : 20.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: accent.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.timer_rounded, color: accent, size: 16),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.inkPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (effectiveHardMode && phase == PomodoroPhase.focus) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: (hardModeBroken
                            ? Colors.amber
                            : const Color(0xFFEF4444))
                        .withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: (hardModeBroken
                              ? Colors.amber
                              : const Color(0xFFEF4444))
                          .withValues(alpha: 0.6),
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
                      if (!narrow) ...[
                        const SizedBox(width: 4),
                        Text(
                          hardModeBroken ? 'تم كسر القفل' : 'صارم 🔒',
                          style: TextStyle(
                            color: palette.inkPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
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
                    color: const Color(0xFF10B981).withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFF34D399).withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    narrow ? 'مفكوك 🔓' : 'الوضع الصارم مفكوك في الراحة 🔓',
                    style: TextStyle(
                      color: palette.inkPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onSetFlipClockMode != null)
              IconButton(
                key: const Key('flip_clock_toggle_btn'),
                tooltip: flipClockMode
                    ? 'العودة للمؤقت الدائري'
                    : 'ساعة القلاب (Flip Clock)',
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: flipClockMode
                    ? IconButton.styleFrom(
                        backgroundColor: palette.accent.withValues(alpha: 0.16),
                        foregroundColor: palette.accent,
                        tapTargetSize: narrow
                            ? MaterialTapTargetSize.shrinkWrap
                            : null,
                        minimumSize: narrow ? const Size(32, 32) : null,
                        padding: compactPadding,
                      )
                    : compactStyle,
                onPressed: () {
                  HapticService.select();
                  onSetFlipClockMode!(!flipClockMode);
                },
                icon: Icon(
                  flipClockMode
                      ? Icons.donut_large_rounded
                      : Icons.flip_rounded,
                  color: flipClockMode ? palette.accent : palette.inkSecondary,
                  size: iconSize,
                ),
              ),
            if (onSetHorizonMode != null)
              IconButton(
                key: const Key('horizon_view_toggle_btn'),
                tooltip: 'وضع الأفق الهادئ (Horizon)',
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: horizonMode
                    ? IconButton.styleFrom(
                        backgroundColor: palette.accent.withValues(alpha: 0.16),
                        foregroundColor: palette.accent,
                        tapTargetSize: narrow
                            ? MaterialTapTargetSize.shrinkWrap
                            : null,
                        minimumSize: narrow ? const Size(32, 32) : null,
                        padding: compactPadding,
                      )
                    : compactStyle,
                onPressed: () {
                  HapticService.select();
                  onSetHorizonMode!(!horizonMode);
                },
                icon: Icon(
                  Icons.landscape_rounded,
                  color: horizonMode ? palette.accent : palette.inkSecondary,
                  size: iconSize,
                ),
              ),
            IconButton(
              tooltip: 'وضع OLED الدائم (شاشة سوداء موفّرة)',
              padding: compactPadding,
              constraints: compactConstraints,
              visualDensity: compactDensity,
              style: compactStyle,
              onPressed: () {
                HapticService.tap();
                onSetOledAodMode(true);
              },
              icon: Icon(
                Icons.nights_stay_rounded,
                color: palette.inkSecondary,
                size: 20,
              ),
            ),
            if (!(effectiveHardMode && phase == PomodoroPhase.focus) &&
                onMinimizeTimer != null)
              IconButton(
                tooltip: 'تصغير للشريط العائم',
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: compactStyle,
                onPressed: () {
                  HapticService.tap();
                  onNotifyFloatingTimer();
                  onMinimizeTimer!();
                },
                icon: Icon(
                  Icons.picture_in_picture_alt_rounded,
                  color: palette.inkSecondary,
                  size: 20,
                ),
              ),
            if (narrow)
              IconButton(
                tooltip: endLabel,
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: compactStyle,
                onPressed: onEndSession,
                icon: Icon(
                  Icons.close_rounded,
                  color: palette.inkSecondary,
                  size: 20,
                ),
              )
            else
              TextButton.icon(
                onPressed: onEndSession,
                icon: Icon(
                  Icons.close_rounded,
                  color: palette.inkSecondary,
                  size: 18,
                ),
                label: Text(
                  endLabel,
                  style: TextStyle(color: palette.inkSecondary),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _roundsRow(SaatyPalette palette) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'جولة ${(focusDoneInCycle + (phase == PomodoroPhase.focus ? 1 : 0)).clamp(1, settings.pomodoroRounds)} من ${settings.pomodoroRounds}',
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        ...List.generate(settings.pomodoroRounds, (idx) {
          final done = idx < focusDoneInCycle;
          final active =
              idx == focusDoneInCycle && phase == PomodoroPhase.focus;
          return Container(
            width: active ? 16 : 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            decoration: BoxDecoration(
              color: done
                  ? const Color(0xFFFFC800)
                  : (active
                        ? palette.accent
                        : palette.inkTertiary.withValues(alpha: 0.35)),
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ],
    );
  }

  Widget _taskTitle(SaatyPalette palette, String task, {required bool wide}) {
    return Text(
      selectedGoal?.title ?? (task.isEmpty ? 'ركّز على مهمتك الحالية' : task),
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: palette.inkPrimary,
        fontSize: wide ? 24 : 17,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _subtaskRow(SaatyPalette palette) {
    final accent = palette.accent;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: canSplitSession
                ? onSwitchSubtask
                : onOpenGoalMilestonePicker,
            // The chip is 34 px tall, which is fine to look at and poor to hit
            // with a finger. The tap target is raised to the 48 px minimum
            // around it rather than by growing the chip: the pill keeps its
            // size and position at 1.0 text scale, and the InkWell that
            // receives the tap fills the extra height.
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: kMinInteractiveDimension,
              ),
              child: Center(
                widthFactor: 1,
                child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: palette.inkPrimary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: palette.inkPrimary.withValues(alpha: 0.18),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.checklist_rounded, color: accent, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _subtaskLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.inkPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: palette.inkSecondary,
                    size: 16,
                  ),
                ],
              ),
            ),
              ),
            ),
          ),
        ),
        if (canSplitSession && selectedMilestone != null) ...[
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: onCompleteSubtaskAndSwitch,
            icon: Icon(Icons.done_all_rounded, color: accent, size: 16),
            label: Text(
              'خلصتها',
              style: TextStyle(
                color: palette.inkPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: TextButton.styleFrom(
              backgroundColor: accent.withValues(alpha: 0.18),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ],
    );
  }

  Widget _timerRing(SaatyPalette palette, double size, double progress) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: progress,
            strokeWidth: size >= 320 ? 14 : 10,
            backgroundColor: palette.track,
            valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
          ),
          Center(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                formatSec(remainingSec),
                style: TextStyle(
                  color: palette.inkPrimary,
                  fontSize: (size * 0.233).clamp(40.0, 104.0),
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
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
    final palette = SaatyPaletteScope.paletteOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the established spacing on regular widths, but reclaim 8px on
        // compact screens where the button row is just wider than its parent.
        final horizontalPadding = constraints.maxWidth < 380 ? 24.0 : 28.0;
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.outlined(
                onPressed: onReset,
                icon: Icon(Icons.refresh, color: palette.inkSecondary),
                tooltip: 'إعادة ضبط',
                style: IconButton.styleFrom(
                  side: BorderSide(
                    color: palette.inkPrimary.withValues(alpha: 0.25),
                  ),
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
                  backgroundColor: palette.accent,
                  // The label ink is part of the accent choice: dark ink on the
                  // bright dark-theme accents, white on the deep light-theme
                  // ones, each measured at 4.5:1 or better.
                  foregroundColor: palette.accentOn,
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
                icon: Icon(
                  Icons.bookmark_add_outlined,
                  color: palette.inkSecondary,
                ),
                tooltip: 'حفظ في الجورنال',
                style: IconButton.styleFrom(
                  side: BorderSide(
                    color: palette.inkPrimary.withValues(alpha: 0.25),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
