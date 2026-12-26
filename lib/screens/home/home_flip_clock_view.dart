import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../services/haptic_service.dart';
import '../../services/pomodoro_service.dart';
import '../../services/sound_service.dart';
import '../../theme/desktop_theme.dart';
import '../../widgets/saaty_flip_clock.dart';

/// True full-screen mechanical Flip Clock surface for focus sessions.
///
/// Adapts layout and proportions per device class:
/// - **Phone Portrait**: stacked vertical `MM` over `SS` cards
/// - **Phone Landscape**: edge-to-edge horizontal `MM : SS` desk clock
/// - **Tablet & Windows Laptop**: large horizontal `MM : SS` with full chrome
///   hidden by the shell and real OS full-screen on Windows.
///
/// Includes 7 built-in colour palettes (with a dedicated pure-black AMOLED
/// mode and subtle minute-based anti-burn-in drift when controls are hidden).
class HomeFlipClockView extends StatefulWidget {
  final int remainingSec;
  final PomodoroPhase phase;
  final bool running;
  final bool effectiveHardMode;
  final bool hardModeBroken;
  final int focusDoneInCycle;
  final int phaseTotalSec;
  final String taskText;
  final Goal? selectedGoal;
  final GoalMilestone? selectedMilestone;
  final AppSettings settings;
  final bool showClockAndBattery;
  final Widget clockPill;
  final FlipClockTheme flipTheme;
  final ValueChanged<FlipClockTheme> onSelectFlipTheme;
  final VoidCallback onToggleAmoledTheme;
  final VoidCallback onExitFlipClock;
  final VoidCallback onRequestStopOrPause;
  final VoidCallback onOpenGoalMilestonePicker;
  final bool canSplitSession;
  final int segmentMinutes;
  final VoidCallback onSwitchSubtask;
  final VoidCallback onCompleteSubtaskAndSwitch;
  final VoidCallback onReset;
  final VoidCallback onCancelSession;
  final VoidCallback onSaveSession;
  final VoidCallback? onMinimizeTimer;
  final VoidCallback onNotifyFloatingTimer;
  final bool isRemoteControlled;
  final Widget? crossDeviceBanner;
  final VoidCallback? onExitRemoteView;
  final bool isDesktop;

  const HomeFlipClockView({
    super.key,
    required this.remainingSec,
    required this.phase,
    required this.running,
    required this.effectiveHardMode,
    required this.hardModeBroken,
    required this.focusDoneInCycle,
    required this.phaseTotalSec,
    required this.taskText,
    required this.selectedGoal,
    required this.selectedMilestone,
    required this.settings,
    required this.showClockAndBattery,
    required this.clockPill,
    required this.flipTheme,
    required this.onSelectFlipTheme,
    required this.onToggleAmoledTheme,
    required this.onExitFlipClock,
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
    required this.onNotifyFloatingTimer,
    this.isRemoteControlled = false,
    this.crossDeviceBanner,
    this.onExitRemoteView,
    this.isDesktop = false,
  });

  @override
  State<HomeFlipClockView> createState() => _HomeFlipClockViewState();
}

class _HomeFlipClockViewState extends State<HomeFlipClockView> {
  static const List<Alignment> _burnInOffsets = <Alignment>[
    Alignment(0.0, -0.04),
    Alignment(0.03, 0.0),
    Alignment(-0.03, 0.03),
    Alignment(0.02, 0.04),
    Alignment(-0.02, -0.02),
  ];

  bool _chromeVisible = true;

  String get _shortPhaseBadge =>
      widget.phase == PomodoroPhase.focus ? 'تركيز' : 'راحة';

  String get _subtaskLabel {
    final milestone = widget.selectedMilestone;
    if (milestone != null) {
      return widget.segmentMinutes > 0
          ? 'الخطوة: ${milestone.text} • ${widget.segmentMinutes} د'
          : 'الخطوة: ${milestone.text}';
    }
    return widget.selectedGoal != null
        ? 'اختر خطوة فرعية'
        : 'ربط بهدف وخطوة فرعية';
  }

  void _toggleChrome() {
    HapticService.select();
    setState(() => _chromeVisible = !_chromeVisible);
  }

  @override
  Widget build(BuildContext context) {
    final appPalette = SaatyPaletteScope.paletteOf(context);
    final appBrightness = Theme.of(context).brightness;
    final colors = widget.flipTheme.resolve(
      appPalette,
      appBrightness,
      amoledDim: widget.flipTheme == FlipClockTheme.amoled && !_chromeVisible,
    );
    final isAmoled = widget.flipTheme == FlipClockTheme.amoled;
    final isAmoledDim = isAmoled && !_chromeVisible;
    final total = widget.phaseTotalSec;
    final progress = total > 0
        ? (widget.remainingSec / total).clamp(0.0, 1.0)
        : 0.0;
    final label = PomodoroService.phaseLabelArabic(widget.phase);
    final displayTask =
        widget.selectedGoal?.title ??
        (widget.taskText.isEmpty ? 'ركّز على مهمتك الحالية' : widget.taskText);
    final shiftIdx = (widget.remainingSec.abs() ~/ 60) % _burnInOffsets.length;

    return PopScope(
      canPop:
          !(widget.effectiveHardMode &&
              widget.running &&
              widget.phase == PomodoroPhase.focus),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.effectiveHardMode && widget.running) {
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
        behavior: HitTestBehavior.translucent,
        onTap: _toggleChrome,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          color: colors.background,
          width: double.infinity,
          height: double.infinity,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxW = constraints.maxWidth;
                final maxH = constraints.maxHeight;
                final isPhonePortrait = maxW < 600 && maxH > maxW;
                final isPhoneLandscape = maxH < 520 && maxW >= maxH;
                final isCompactHeight = maxH < 520;
                final hPad = maxW >= 900 ? 40.0 : (maxW >= 600 ? 28.0 : 18.0);
                final vPad = isCompactHeight ? 8.0 : 14.0;
                final clockDirection = isPhonePortrait
                    ? Axis.vertical
                    : Axis.horizontal;

                final double maxTileWidth;
                final double maxTileHeight;
                if (isPhonePortrait) {
                  maxTileWidth = 280;
                  maxTileHeight = 230;
                } else if (isPhoneLandscape) {
                  maxTileWidth = 280;
                  maxTileHeight = 260;
                } else if (maxW < 900) {
                  maxTileWidth = 320;
                  maxTileHeight = 350;
                } else {
                  maxTileWidth = 380;
                  maxTileHeight = 410;
                }

                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: hPad,
                    vertical: vPad,
                  ),
                  child: Column(
                    children: [
                      if (_chromeVisible) ...[
                        _header(
                          colors,
                          label,
                          isAmoled: isAmoled,
                          narrow: maxW < 400,
                        ),
                        if (maxH >= 340) ...[
                          SizedBox(height: isCompactHeight ? 4 : 8),
                          _themeSwatchBar(colors),
                        ],
                        if (widget.showClockAndBattery && maxH >= 540) ...[
                          const SizedBox(height: 8),
                          Center(child: widget.clockPill),
                        ],
                      ],
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, bodyConstraints) {
                            final bodyH = bodyConstraints.maxHeight;
                            final tightHeight = bodyH < 240;
                            final showTaskInTight = bodyH >= 150;
                            final showMeta = _chromeVisible && !tightHeight;

                            final clockWidget = SaatyFlipClock.fromSeconds(
                              remainingSec: widget.remainingSec,
                              phaseBadge: isAmoledDim ? null : _shortPhaseBadge,
                              progress: isAmoledDim ? null : progress,
                              showProgressBar: !isAmoledDim,
                              amoledDim: isAmoledDim,
                              flipTheme: widget.flipTheme,
                              direction: clockDirection,
                              maxTileWidth: maxTileWidth,
                              maxTileHeight: maxTileHeight,
                            );

                            final inner = Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (showMeta) ...[
                                  _roundsRow(colors),
                                  SizedBox(height: isPhonePortrait ? 8 : 10),
                                  _taskTitle(
                                    colors,
                                    displayTask,
                                    wide: maxW >= 600,
                                  ),
                                  SizedBox(height: isPhonePortrait ? 6 : 10),
                                  _subtaskRow(colors),
                                  SizedBox(height: isPhonePortrait ? 16 : 22),
                                ] else if (_chromeVisible &&
                                    tightHeight &&
                                    showTaskInTight) ...[
                                  Text(
                                    displayTask,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.ink,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                Flexible(child: clockWidget),
                              ],
                            );

                            if (isAmoledDim) {
                              return AnimatedAlign(
                                duration: const Duration(milliseconds: 1400),
                                curve: Curves.easeInOut,
                                alignment: _burnInOffsets[shiftIdx],
                                child: inner,
                              );
                            }
                            return Center(child: inner);
                          },
                        ),
                      ),
                      if (_chromeVisible) ...[
                        SizedBox(height: isCompactHeight ? 8 : 14),
                        _footer(colors),
                        if (maxH >= 520) ...[
                          const SizedBox(height: 8),
                          Text(
                            widget.isDesktop
                                ? 'اضغط على الخلفية لإخفاء الأزرار · Esc للخروج'
                                : 'اضغط على الخلفية لإخفاء الأزرار',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.inkMuted.withValues(alpha: 0.72),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(
    FlipClockPalette colors,
    String label, {
    required bool isAmoled,
    required bool narrow,
  }) {
    return Row(
      children: [
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.accent.withValues(alpha: 0.42)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timer_rounded, color: colors.accent, size: 16),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.ink,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.effectiveHardMode &&
            widget.phase == PomodoroPhase.focus) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: (widget.hardModeBroken
                      ? Colors.amber
                      : const Color(0xFFEF4444))
                  .withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: (widget.hardModeBroken
                        ? Colors.amber
                        : const Color(0xFFEF4444))
                    .withValues(alpha: 0.6),
              ),
            ),
            child: Icon(
              widget.hardModeBroken
                  ? Icons.warning_amber_rounded
                  : Icons.lock_rounded,
              color: widget.hardModeBroken
                  ? Colors.amber
                  : const Color(0xFFFCA5A5),
              size: 14,
            ),
          ),
        ],
        const Spacer(),
        IconButton(
          key: const Key('flip_clock_amoled_btn'),
          tooltip: isAmoled ? 'إيقاف وضع AMOLED' : 'وضع AMOLED الأسود',
          style: isAmoled
              ? IconButton.styleFrom(
                  backgroundColor: colors.accent.withValues(alpha: 0.2),
                  foregroundColor: colors.accent,
                )
              : null,
          onPressed: () {
            HapticService.select();
            widget.onToggleAmoledTheme();
          },
          icon: Icon(
            Icons.nights_stay_rounded,
            color: isAmoled ? colors.accent : colors.inkMuted,
            size: 20,
          ),
        ),
        IconButton(
          key: const Key('flip_clock_toggle_btn'),
          tooltip: 'العودة للمؤقت الدائري',
          onPressed: () {
            HapticService.select();
            widget.onExitFlipClock();
          },
          icon: Icon(
            Icons.donut_large_rounded,
            color: colors.inkMuted,
            size: 20,
          ),
        ),
        if (!(widget.effectiveHardMode &&
                widget.phase == PomodoroPhase.focus) &&
            widget.onMinimizeTimer != null)
          IconButton(
            tooltip: 'تصغير للشريط العائم',
            onPressed: () {
              HapticService.tap();
              widget.onNotifyFloatingTimer();
              widget.onMinimizeTimer!();
            },
            icon: Icon(
              Icons.picture_in_picture_alt_rounded,
              color: colors.inkMuted,
              size: 20,
            ),
          ),
        if (narrow)
          IconButton(
            tooltip: 'إنهاء الجلسة',
            onPressed: widget.onCancelSession,
            icon: Icon(Icons.close_rounded, color: colors.inkMuted, size: 20),
          )
        else
          TextButton.icon(
            onPressed: widget.onCancelSession,
            icon: Icon(Icons.close_rounded, color: colors.inkMuted, size: 18),
            label: Text(
              'إنهاء الجلسة',
              style: TextStyle(color: colors.inkMuted),
            ),
          ),
      ],
    );
  }

  Widget _themeSwatchBar(FlipClockPalette colors) {
    return Center(
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: colors.chromeSurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.border),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final theme in FlipClockTheme.values)
                _swatchItem(theme, colors),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swatchItem(FlipClockTheme theme, FlipClockPalette activeColors) {
    final selected = theme == widget.flipTheme;
    return Semantics(
      label: theme.labelAr,
      selected: selected,
      button: true,
      child: Tooltip(
        message: theme.labelAr,
        child: InkWell(
          key: Key('flip_clock_theme_${theme.key}'),
          customBorder: const CircleBorder(),
          onTap: () {
            HapticService.select();
            widget.onSelectFlipTheme(theme);
          },
          child: SizedBox(
            width: 34,
            height: 34,
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? activeColors.accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: _swatchDot(theme, activeColors),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _swatchDot(FlipClockTheme theme, FlipClockPalette activeColors) {
    if (theme == FlipClockTheme.app) {
      return DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              activeColors.isLight ? Colors.white : const Color(0xFF334155),
              activeColors.accent,
            ],
          ),
          border: Border.all(color: activeColors.border, width: 0.8),
        ),
      );
    }
    if (theme == FlipClockTheme.amoled) {
      return DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.55),
            width: 1,
          ),
        ),
        child: const Center(
          child: Icon(Icons.nights_stay_rounded, size: 9, color: Colors.white),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.swatchColor,
        border: Border.all(
          color: theme == FlipClockTheme.paper
              ? const Color(0xFFBDB3A2)
              : Colors.white.withValues(alpha: 0.22),
          width: 0.8,
        ),
      ),
    );
  }

  Widget _roundsRow(FlipClockPalette colors) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'جولة ${(widget.focusDoneInCycle + (widget.phase == PomodoroPhase.focus ? 1 : 0)).clamp(1, widget.settings.pomodoroRounds)} من ${widget.settings.pomodoroRounds}',
          style: TextStyle(
            color: colors.inkMuted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        ...List.generate(widget.settings.pomodoroRounds, (idx) {
          final done = idx < widget.focusDoneInCycle;
          final active =
              idx == widget.focusDoneInCycle &&
              widget.phase == PomodoroPhase.focus;
          return Container(
            width: active ? 16 : 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            decoration: BoxDecoration(
              color: done
                  ? const Color(0xFFFFC800)
                  : (active
                        ? colors.accent
                        : colors.inkMuted.withValues(alpha: 0.35)),
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ],
    );
  }

  Widget _taskTitle(
    FlipClockPalette colors,
    String task, {
    required bool wide,
  }) {
    return Text(
      task,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: colors.ink,
        fontSize: wide ? 22 : 17,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _subtaskRow(FlipClockPalette colors) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: widget.canSplitSession
                ? widget.onSwitchSubtask
                : widget.onOpenGoalMilestonePicker,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: colors.ink.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: colors.ink.withValues(alpha: 0.16)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.checklist_rounded, color: colors.accent, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _subtaskLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: colors.inkMuted,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (widget.canSplitSession && widget.selectedMilestone != null) ...[
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: widget.onCompleteSubtaskAndSwitch,
            icon: Icon(Icons.done_all_rounded, color: colors.accent, size: 16),
            label: Text(
              'خلصتها',
              style: TextStyle(
                color: colors.ink,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: TextButton.styleFrom(
              backgroundColor: colors.accent.withValues(alpha: 0.18),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ],
    );
  }

  Widget _footer(FlipClockPalette colors) {
    if (widget.isRemoteControlled) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.crossDeviceBanner != null) widget.crossDeviceBanner!,
          if (widget.onExitRemoteView != null) ...[
            const SizedBox(height: 10),
            TextButton(
              onPressed: widget.onExitRemoteView,
              child: Text(
                'العودة للرئيسية',
                style: TextStyle(color: colors.inkMuted),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.outlined(
                onPressed: widget.onReset,
                icon: Icon(Icons.refresh, color: colors.inkMuted),
                tooltip: 'إعادة ضبط',
                style: IconButton.styleFrom(
                  side: BorderSide(color: colors.border),
                ),
              ),
              const SizedBox(width: 18),
              FilledButton.icon(
                onPressed: widget.onRequestStopOrPause,
                icon: Icon(
                  widget.running
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
                label: Text(widget.running ? 'إيقاف مؤقت' : 'متابعة'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.accent,
                  foregroundColor: colors.accentOn,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                    vertical: 12,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 18),
              IconButton.outlined(
                onPressed: widget.onSaveSession,
                icon: Icon(Icons.bookmark_add_outlined, color: colors.inkMuted),
                tooltip: 'حفظ في الجورنال',
                style: IconButton.styleFrom(
                  side: BorderSide(color: colors.border),
                ),
              ),
            ],
          ),
        ),
        if (widget.crossDeviceBanner != null) ...[
          const SizedBox(height: 10),
          widget.crossDeviceBanner!,
        ],
      ],
    );
  }
}
