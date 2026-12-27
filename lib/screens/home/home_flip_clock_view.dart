import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../services/haptic_service.dart';
import '../../services/pomodoro_service.dart';
import '../../theme/desktop_theme.dart';
import '../../widgets/saaty_flip_clock.dart';
import 'focus_session_chrome.dart';

/// True full-screen mechanical Flip Clock surface for focus sessions.
///
/// The clock and its task line sit on a motionless [Stack] layer so fading the
/// surrounding controls never causes a vertical jump. Chrome (top header and
/// bottom controls) fades out automatically after [autoHideDuration] while a
/// session is running, or immediately when switching to pure-black AMOLED mode,
/// and fades back in on hover (desktop) or tap.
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
  final VoidCallback onEndSession;

  /// Text of the end control (#169).
  final String endLabel;
  final VoidCallback onSaveSession;
  final VoidCallback? onMinimizeTimer;
  final VoidCallback onNotifyFloatingTimer;
  final bool isRemoteControlled;
  final Widget? crossDeviceBanner;
  final VoidCallback? onExitRemoteView;
  final bool isDesktop;
  final FocusRotationMode rotationMode;
  final bool rotatedIsLandscape;
  final VoidCallback? onCycleRotation;
  final VoidCallback? onOpenHorizonView;
  final Duration autoHideDuration;
  final bool autoHideEnabled;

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
    required this.onEndSession,
    required this.endLabel,
    required this.onSaveSession,
    required this.onMinimizeTimer,
    required this.onNotifyFloatingTimer,
    this.isRemoteControlled = false,
    this.crossDeviceBanner,
    this.onExitRemoteView,
    this.isDesktop = false,
    this.rotationMode = FocusRotationMode.auto,
    this.rotatedIsLandscape = true,
    this.onCycleRotation,
    this.onOpenHorizonView,
    this.autoHideDuration = const Duration(seconds: 3),
    this.autoHideEnabled = true,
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
  bool _paletteOpen = false;
  Timer? _idleTimer;
  Timer? _rotationToastTimer;
  String? _rotationToast;

  @override
  void initState() {
    super.initState();
    _scheduleAutoHide();
  }

  @override
  void didUpdateWidget(covariant HomeFlipClockView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rotationMode != widget.rotationMode) {
      _showRotationToast(
        widget.rotationMode.statusLabel(
          rotatedIsLandscape: widget.rotatedIsLandscape,
        ),
      );
    }
    if (!oldWidget.running && widget.running) {
      if (_chromeVisible) _scheduleAutoHide();
    } else if (oldWidget.running && !widget.running) {
      _idleTimer?.cancel();
      if (!_chromeVisible) {
        setState(() => _chromeVisible = true);
      }
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _rotationToastTimer?.cancel();
    super.dispose();
  }

  void _showRotationToast(String message) {
    _rotationToastTimer?.cancel();
    setState(() => _rotationToast = message);
    _rotationToastTimer = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted) return;
      setState(() => _rotationToast = null);
    });
  }

  void _scheduleAutoHide([Duration? delay]) {
    _idleTimer?.cancel();
    if (!widget.autoHideEnabled || !widget.running || _paletteOpen) return;
    _idleTimer = Timer(delay ?? widget.autoHideDuration, () {
      if (!mounted) return;
      setState(() {
        _chromeVisible = false;
        _paletteOpen = false;
      });
    });
  }

  void _revealChrome({bool resetTimer = true}) {
    if (!_chromeVisible) {
      setState(() => _chromeVisible = true);
    }
    if (resetTimer) _scheduleAutoHide();
  }

  void _toggleChromeOnTap() {
    HapticService.select();
    if (_chromeVisible) {
      _idleTimer?.cancel();
      setState(() {
        _chromeVisible = false;
        _paletteOpen = false;
      });
    } else {
      _revealChrome();
    }
  }

  void _togglePalette() {
    HapticService.select();
    setState(() {
      _chromeVisible = true;
      _paletteOpen = !_paletteOpen;
    });
    if (_paletteOpen) {
      _idleTimer?.cancel();
    } else {
      _scheduleAutoHide();
    }
  }

  void _handleSelectTheme(FlipClockTheme theme) {
    HapticService.select();
    widget.onSelectFlipTheme(theme);
    setState(() {
      _paletteOpen = false;
      if (theme == FlipClockTheme.amoled) {
        _chromeVisible = false;
      }
    });
    if (theme == FlipClockTheme.amoled) {
      _idleTimer?.cancel();
    } else {
      _scheduleAutoHide(const Duration(milliseconds: 1200));
    }
  }

  void _handleToggleAmoled() {
    HapticService.select();
    final enteringAmoled = widget.flipTheme != FlipClockTheme.amoled;
    widget.onToggleAmoledTheme();
    if (enteringAmoled) {
      _idleTimer?.cancel();
      setState(() {
        _chromeVisible = false;
        _paletteOpen = false;
      });
    } else {
      setState(() {
        _chromeVisible = true;
        _paletteOpen = false;
      });
      _scheduleAutoHide();
    }
  }

  String get _shortPhaseBadge =>
      widget.phase == PomodoroPhase.focus ? 'تركيز' : 'راحة';

  String get _subtaskLabel {
    final milestone = widget.selectedMilestone;
    if (milestone != null) {
      return widget.segmentMinutes > 0
          ? 'الخطوة: ${milestone.text} • ${widget.segmentMinutes} د'
          : 'الخطوة: ${milestone.text}';
    }
    return widget.selectedGoal != null
        ? 'اختر خطوة فرعية'
        : 'ربط بهدف وخطوة فرعية';
  }

  @override
  Widget build(BuildContext context) {
    final appPalette = SaatyPaletteScope.paletteOf(context);
    final appBrightness = Theme.of(context).brightness;
    final isAmoled = widget.flipTheme == FlipClockTheme.amoled;
    final isAmoledDim = isAmoled && !_chromeVisible;
    final colors = widget.flipTheme.resolve(
      appPalette,
      appBrightness,
      amoledDim: isAmoledDim,
    );
    final total = widget.phaseTotalSec;
    final progress = total > 0
        ? (widget.remainingSec / total).clamp(0.0, 1.0)
        : 0.0;
    final label = PomodoroService.phaseLabelArabic(widget.phase);
    final displayTask =
        widget.selectedGoal?.title ??
        (widget.taskText.isEmpty ? 'ركّز على مهمتك الحالية' : widget.taskText);

    return HardModePopGuard(
      blockPop:
          widget.effectiveHardMode &&
          widget.running &&
          widget.phase == PomodoroPhase.focus,
      child: MouseRegion(
        onHover: widget.isDesktop ? (_) => _revealChrome() : null,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _toggleChromeOnTap,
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
                  final hPad = maxW >= 900 ? 36.0 : (maxW >= 600 ? 24.0 : 16.0);
                  final edgeVPad = isCompactHeight ? 8.0 : 14.0;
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

                  final showMeta = maxH >= 520 && !widget.isRemoteControlled;
                  final hasBanner = widget.crossDeviceBanner != null;
                  final heroClearanceTop = isCompactHeight ? 52.0 : 68.0;
                  final double heroClearanceBottom;
                  if (isCompactHeight) {
                    heroClearanceBottom = 58.0;
                  } else if (!showMeta) {
                    heroClearanceBottom = hasBanner ? 140.0 : 96.0;
                  } else {
                    // Reserve full room for rounds + subtask chip (which wraps
                    // on narrow portrait phones) + controls + optional banner
                    // so the progress bar never overlaps the bottom chrome.
                    final metaReserve = maxW < 480 ? 78.0 : 46.0;
                    const controlsReserve = 58.0;
                    final bannerReserve = hasBanner ? 58.0 : 0.0;
                    heroClearanceBottom =
                        edgeVPad +
                        metaReserve +
                        controlsReserve +
                        bannerReserve +
                        12.0;
                  }

                  final heroContent = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (maxH >= 220) ...[
                        Text(
                          displayTask,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _chromeVisible && !isAmoledDim
                                ? colors.ink
                                : colors.inkMuted,
                            fontSize: maxW >= 600 ? 19 : 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: isPhonePortrait ? 14 : 18),
                      ],
                      Flexible(
                        child: SaatyFlipClock.fromSeconds(
                          remainingSec: widget.remainingSec,
                          phaseBadge: isAmoledDim ? null : _shortPhaseBadge,
                          progress: isAmoledDim ? null : progress,
                          showProgressBar: !isAmoledDim,
                          amoledDim: isAmoledDim,
                          flipTheme: widget.flipTheme,
                          direction: clockDirection,
                          maxTileWidth: maxTileWidth,
                          maxTileHeight: maxTileHeight,
                        ),
                      ),
                    ],
                  );

                  return Stack(
                    children: [
                      // Layer 1: Motionless hero clock & task line.
                      Positioned.fill(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            hPad,
                            heroClearanceTop,
                            hPad,
                            heroClearanceBottom,
                          ),
                          child: isAmoledDim
                              ? OledBurnInShift(
                                  remainingSec: widget.remainingSec,
                                  offsets: _burnInOffsets,
                                  child: heroContent,
                                )
                              : Center(child: heroContent),
                        ),
                      ),

                      // Layer 2: Floating top chrome + on-demand palette.
                      Positioned(
                        top: edgeVPad,
                        left: hPad,
                        right: hPad,
                        child: AnimatedOpacity(
                          key: const Key('flip_clock_top_chrome'),
                          opacity: _chromeVisible ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOutCubic,
                          child: IgnorePointer(
                            ignoring: !_chromeVisible,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _header(
                                  colors,
                                  label,
                                  isAmoled: isAmoled,
                                  narrow: maxW < 520,
                                ),
                                if (_paletteOpen) ...[
                                  const SizedBox(height: 8),
                                  _themeSwatchBar(colors),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Transient rotation / lock status pill.
                      Positioned(
                        top: edgeVPad + (isCompactHeight ? 46.0 : 54.0),
                        left: hPad,
                        right: hPad,
                        child: Center(
                          child: FocusRotationStatusPill(
                            message: _rotationToast,
                            surfaceColor: colors.chromeSurface,
                            borderColor: colors.border,
                            inkColor: colors.ink,
                            icon: widget.rotationMode.icon(
                              rotatedIsLandscape: widget.rotatedIsLandscape,
                            ),
                          ),
                        ),
                      ),

                      // Layer 3: Floating bottom chrome.
                      Positioned(
                        bottom: edgeVPad,
                        left: hPad,
                        right: hPad,
                        child: AnimatedOpacity(
                          key: const Key('flip_clock_bottom_chrome'),
                          opacity: _chromeVisible ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOutCubic,
                          child: IgnorePointer(
                            ignoring: !_chromeVisible,
                            child: _bottomChrome(
                              colors,
                              showMeta: showMeta,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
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
                  padding: EdgeInsets.symmetric(
                    horizontal: narrow ? 10 : 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: colors.accent.withValues(alpha: 0.42),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_rounded,
                        color: colors.accent,
                        size: narrow ? 14 : 16,
                      ),
                      SizedBox(width: narrow ? 4 : 6),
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
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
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
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: const Key('flip_clock_palette_btn'),
              tooltip: 'تغيير ألوان الساعة',
              padding: compactPadding,
              constraints: compactConstraints,
              visualDensity: compactDensity,
              style: _paletteOpen
                  ? IconButton.styleFrom(
                      backgroundColor: colors.accent.withValues(alpha: 0.2),
                      foregroundColor: colors.accent,
                      tapTargetSize: narrow
                          ? MaterialTapTargetSize.shrinkWrap
                          : null,
                      minimumSize: narrow ? const Size(32, 32) : null,
                      padding: compactPadding,
                    )
                  : compactStyle,
              onPressed: _togglePalette,
              icon: Icon(
                Icons.palette_outlined,
                color: _paletteOpen ? colors.accent : colors.inkMuted,
                size: iconSize,
              ),
            ),
            IconButton(
              key: const Key('flip_clock_amoled_btn'),
              tooltip: isAmoled ? 'إيقاف وضع AMOLED' : 'وضع AMOLED الأسود',
              padding: compactPadding,
              constraints: compactConstraints,
              visualDensity: compactDensity,
              style: isAmoled
                  ? IconButton.styleFrom(
                      backgroundColor: colors.accent.withValues(alpha: 0.2),
                      foregroundColor: colors.accent,
                      tapTargetSize: narrow
                          ? MaterialTapTargetSize.shrinkWrap
                          : null,
                      minimumSize: narrow ? const Size(32, 32) : null,
                      padding: compactPadding,
                    )
                  : compactStyle,
              onPressed: _handleToggleAmoled,
              icon: Icon(
                Icons.nights_stay_rounded,
                color: isAmoled ? colors.accent : colors.inkMuted,
                size: iconSize,
              ),
            ),
            if (widget.onCycleRotation != null)
              FocusRotationButton(
                key: const Key('flip_clock_rotate_btn'),
                mode: widget.rotationMode,
                rotatedIsLandscape: widget.rotatedIsLandscape,
                onPressed: () {
                  _revealChrome();
                  widget.onCycleRotation!();
                },
                activeColor: colors.accent,
                mutedColor: colors.inkMuted,
                narrow: narrow,
              ),
            if (widget.onOpenHorizonView != null)
              IconButton(
                key: const Key('flip_to_horizon_btn'),
                tooltip: 'وضع الأفق الهادئ (Horizon)',
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: compactStyle,
                onPressed: () {
                  HapticService.select();
                  widget.onOpenHorizonView!();
                },
                icon: Icon(
                  Icons.landscape_rounded,
                  color: colors.inkMuted,
                  size: iconSize,
                ),
              ),
            IconButton(
              key: const Key('flip_clock_toggle_btn'),
              tooltip: 'العودة للمؤقت الدائري',
              padding: compactPadding,
              constraints: compactConstraints,
              visualDensity: compactDensity,
              style: compactStyle,
              onPressed: () {
                HapticService.select();
                widget.onExitFlipClock();
              },
              icon: Icon(
                Icons.donut_large_rounded,
                color: colors.inkMuted,
                size: iconSize,
              ),
            ),
            if (!(widget.effectiveHardMode &&
                    widget.phase == PomodoroPhase.focus) &&
                widget.onMinimizeTimer != null)
              IconButton(
                tooltip: 'تصغير للشريط العائم',
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: compactStyle,
                onPressed: () {
                  HapticService.tap();
                  widget.onNotifyFloatingTimer();
                  widget.onMinimizeTimer!();
                },
                icon: Icon(
                  Icons.picture_in_picture_alt_rounded,
                  color: colors.inkMuted,
                  size: iconSize,
                ),
              ),
            if (narrow)
              IconButton(
                tooltip: widget.endLabel,
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: compactStyle,
                onPressed: () {
                  _revealChrome();
                  widget.onEndSession();
                },
                icon: Icon(
                  Icons.close_rounded,
                  color: colors.inkMuted,
                  size: iconSize,
                ),
              )
            else
              TextButton.icon(
                onPressed: () {
                  _revealChrome();
                  widget.onEndSession();
                },
                icon: Icon(Icons.close_rounded, color: colors.inkMuted, size: 18),
                label: Text(
                  widget.endLabel,
                  style: TextStyle(color: colors.inkMuted),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _themeSwatchBar(FlipClockPalette colors) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 8),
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
          onTap: () => _handleSelectTheme(theme),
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

  Widget _bottomChrome(FlipClockPalette colors, {required bool showMeta}) {
    if (widget.isRemoteControlled) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.crossDeviceBanner != null)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: widget.crossDeviceBanner!,
              ),
            ),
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
        if (showMeta) ...[
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              _roundsPill(colors),
              _subtaskChip(colors),
            ],
          ),
          const SizedBox(height: 10),
        ],
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.outlined(
                onPressed: () {
                  _revealChrome();
                  widget.onReset();
                },
                icon: Icon(Icons.refresh, color: colors.inkMuted),
                tooltip: 'إعادة ضبط',
                style: IconButton.styleFrom(
                  side: BorderSide(color: colors.border),
                ),
              ),
              const SizedBox(width: 18),
              FilledButton.icon(
                onPressed: () {
                  _revealChrome();
                  widget.onRequestStopOrPause();
                },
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
                onPressed: () {
                  _revealChrome();
                  widget.onSaveSession();
                },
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
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: widget.crossDeviceBanner!,
            ),
          ),
        ],
      ],
    );
  }

  Widget _roundsPill(FlipClockPalette colors) {
    return Row(
      mainAxisSize: MainAxisSize.min,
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

  Widget _subtaskChip(FlipClockPalette colors) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            _revealChrome();
            if (widget.canSplitSession) {
              widget.onSwitchSubtask();
            } else {
              widget.onOpenGoalMilestonePicker();
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: colors.ink.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.ink.withValues(alpha: 0.16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.checklist_rounded, color: colors.accent, size: 15),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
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
        if (widget.canSplitSession && widget.selectedMilestone != null) ...[
          const SizedBox(width: 6),
          TextButton.icon(
            onPressed: () {
              _revealChrome();
              widget.onCompleteSubtaskAndSwitch();
            },
            icon: Icon(Icons.done_all_rounded, color: colors.accent, size: 15),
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
}
