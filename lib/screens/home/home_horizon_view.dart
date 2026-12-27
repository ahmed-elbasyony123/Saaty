import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../services/haptic_service.dart';
import '../../services/pomodoro_service.dart';
import '../../services/sound_service.dart';
import '../../widgets/saaty_horizon_backdrop.dart';
import 'focus_session_chrome.dart';

/// Serene full-screen landscape focus view inspired by calm atmospheric timers.
///
/// The countdown, task title, and subtle sunrise/moon horizon live on motionless
/// stack layers so fading the surrounding controls never shifts the focal point.
class HomeHorizonView extends StatefulWidget {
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
  final HorizonTheme horizonTheme;
  final ValueChanged<HorizonTheme> onSelectHorizonTheme;
  final VoidCallback onSwitchToFlipClock;
  final VoidCallback onExitHorizonView;
  final VoidCallback onRequestStopOrPause;
  final VoidCallback onOpenGoalMilestonePicker;
  final bool canSplitSession;
  final int segmentMinutes;
  final VoidCallback onSwitchSubtask;
  final VoidCallback onCompleteSubtaskAndSwitch;
  final VoidCallback onReset;
  final VoidCallback onEndSession;

  /// Opens the new-set action on the round indicator (#171).
  final VoidCallback? onStartNewSet;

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
  final Duration autoHideDuration;
  final bool autoHideEnabled;
  final bool animateBackdrop;
  final bool playOpenSound;

  const HomeHorizonView({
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
    required this.horizonTheme,
    required this.onSelectHorizonTheme,
    required this.onSwitchToFlipClock,
    required this.onExitHorizonView,
    required this.onRequestStopOrPause,
    required this.onOpenGoalMilestonePicker,
    required this.canSplitSession,
    required this.segmentMinutes,
    required this.onSwitchSubtask,
    required this.onCompleteSubtaskAndSwitch,
    required this.onReset,
    required this.onEndSession,
    this.onStartNewSet,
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
    this.autoHideDuration = const Duration(seconds: 3),
    this.autoHideEnabled = true,
    this.animateBackdrop = true,
    this.playOpenSound = true,
  });

  @override
  State<HomeHorizonView> createState() => _HomeHorizonViewState();
}

class _HomeHorizonViewState extends State<HomeHorizonView> {
  static const List<Alignment> _burnInOffsets = <Alignment>[
    Alignment(0.0, -0.24),
    Alignment(0.04, -0.18),
    Alignment(-0.04, -0.14),
    Alignment(0.02, -0.12),
    Alignment(-0.02, -0.22),
  ];

  bool _chromeVisible = true;
  bool _paletteOpen = false;
  Timer? _idleTimer;
  Timer? _rotationToastTimer;
  String? _rotationToast;

  @override
  void initState() {
    super.initState();
    if (widget.playOpenSound) {
      SoundService.horizonOpen();
    }
    _scheduleAutoHide();
  }

  @override
  void didUpdateWidget(covariant HomeHorizonView oldWidget) {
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

  void _handleSelectTheme(HorizonTheme theme) {
    HapticService.select();
    widget.onSelectHorizonTheme(theme);
    setState(() {
      _paletteOpen = false;
      if (theme == HorizonTheme.amoledNight) {
        _chromeVisible = false;
      }
    });
    if (theme == HorizonTheme.amoledNight) {
      _idleTimer?.cancel();
    } else {
      _scheduleAutoHide(const Duration(milliseconds: 1200));
    }
  }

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

  String get _endTimeSubtitle {
    if (widget.remainingSec < 0) return 'وقت إضافي';
    if (!widget.running) return 'متوقف مؤقتاً';
    final end = DateTime.now().add(Duration(seconds: widget.remainingSec));
    final period = end.hour < 12 ? 'ص' : 'م';
    final hour12 = end.hour % 12 == 0 ? 12 : end.hour % 12;
    final hh = hour12.toString().padLeft(2, '0');
    final mm = end.minute.toString().padLeft(2, '0');
    return 'متبقي • ينتهي $hh:$mm $period';
  }

  @override
  Widget build(BuildContext context) {
    final isAmoled = widget.horizonTheme == HorizonTheme.amoledNight;
    final isAmoledDim = isAmoled && !_chromeVisible;
    final palette = widget.horizonTheme.resolve(amoledDim: isAmoledDim);
    final total = widget.phaseTotalSec;
    final elapsedProgress = total > 0
        ? (1.0 - (widget.remainingSec / total)).clamp(0.0, 1.0)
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
          child: SizedBox.expand(
            child: Stack(
              children: [
                // Layer 0: Atmospheric evolving mountain landscape.
                Positioned.fill(
                  child: SaatyHorizonBackdrop(
                    progress: elapsedProgress,
                    theme: widget.horizonTheme,
                    amoledDim: isAmoledDim,
                    animate: widget.animateBackdrop,
                  ),
                ),

                // SafeArea layers for clock and floating chrome.
                Positioned.fill(
                  child: SafeArea(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final maxW = constraints.maxWidth;
                        final maxH = constraints.maxHeight;
                        final isCompactHeight = maxH < 520;
                        final hPad =
                            maxW >= 900 ? 36.0 : (maxW >= 600 ? 24.0 : 16.0);
                        final edgeVPad = isCompactHeight ? 8.0 : 14.0;
                        final showMeta =
                            maxH >= 520 && !widget.isRemoteControlled;
                        final clockFontSize = (math.min(maxW, maxH) * 0.165)
                            .clamp(62.0, 108.0);
                        final heroTopPad = isCompactHeight ? 48.0 : 72.0;
                        final heroBottomPad = isCompactHeight
                            ? 68.0
                            : (maxH * 0.24).clamp(112.0, 210.0);

                        final heroContent = Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (maxH >= 240) ...[
                              AnimatedOpacity(
                                opacity: _chromeVisible ? 0.90 : 0.65,
                                duration: const Duration(milliseconds: 320),
                                child: Text(
                                  displayTask,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.ink,
                                    fontSize: maxW >= 600 ? 18 : 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              SizedBox(height: isCompactHeight ? 4 : 8),
                            ],
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                PomodoroService.formatClock(
                                  widget.remainingSec,
                                ),
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                  color: palette.ink,
                                  fontSize: clockFontSize,
                                  fontWeight: FontWeight.w300,
                                  letterSpacing: 3.0,
                                  height: 1.05,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            if (maxH >= 260) ...[
                              SizedBox(height: isCompactHeight ? 4 : 8),
                              AnimatedOpacity(
                                opacity: _chromeVisible ? 0.85 : 0.50,
                                duration: const Duration(milliseconds: 320),
                                child: Text(
                                  _endTimeSubtitle,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.inkMuted,
                                    fontSize: maxW >= 600 ? 14 : 12.5,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            if (!isAmoledDim) ...[
                              SizedBox(height: isCompactHeight ? 10 : 14),
                              AnimatedOpacity(
                                opacity: _chromeVisible ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 320),
                                child: SizedBox(
                                  width: math.min(220.0, maxW * 0.56),
                                  height: 2.5,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: LinearProgressIndicator(
                                      value: elapsedProgress,
                                      backgroundColor: palette.inkMuted
                                          .withValues(alpha: 0.24),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        palette.accent,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        );

                        return Stack(
                          children: [
                            // Layer 1: Motionless hero clock floating in open sky.
                            Positioned.fill(
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  hPad,
                                  heroTopPad,
                                  hPad,
                                  heroBottomPad,
                                ),
                                child: isAmoledDim
                                    ? OledBurnInShift(
                                        remainingSec: widget.remainingSec,
                                        offsets: _burnInOffsets,
                                        child: heroContent,
                                      )
                                    : Align(
                                        alignment: const Alignment(0.0, -0.18),
                                        child: heroContent,
                                      ),
                              ),
                            ),

                            // Layer 2: Floating translucent top chrome + swatch bar.
                            Positioned(
                              top: edgeVPad,
                              left: hPad,
                              right: hPad,
                              child: AnimatedOpacity(
                                key: const Key('horizon_top_chrome'),
                                opacity: _chromeVisible ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 320),
                                curve: Curves.easeOutCubic,
                                child: IgnorePointer(
                                  ignoring: !_chromeVisible,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _header(
                                        palette,
                                        label,
                                        narrow: maxW < 520,
                                      ),
                                      if (_paletteOpen) ...[
                                        const SizedBox(height: 8),
                                        _themeSwatchBar(palette),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // Layer 3: Transient rotation / lock status pill.
                            Positioned(
                              top: edgeVPad + (isCompactHeight ? 46.0 : 54.0),
                              left: hPad,
                              right: hPad,
                              child: Center(
                                child: FocusRotationStatusPill(
                                  message: _rotationToast,
                                  surfaceColor: palette.chromeSurface
                                      .withValues(alpha: 0.90),
                                  borderColor: palette.border,
                                  inkColor: palette.ink,
                                  icon: widget.rotationMode.icon(
                                    rotatedIsLandscape:
                                        widget.rotatedIsLandscape,
                                  ),
                                ),
                              ),
                            ),

                            // Layer 4: Floating bottom chrome.
                            Positioned(
                              bottom: edgeVPad,
                              left: hPad,
                              right: hPad,
                              child: AnimatedOpacity(
                                key: const Key('horizon_bottom_chrome'),
                                opacity: _chromeVisible ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 320),
                                curve: Curves.easeOutCubic,
                                child: IgnorePointer(
                                  ignoring: !_chromeVisible,
                                  child: _bottomChrome(
                                    palette,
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(
    HorizonPalette palette,
    String label, {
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
    final glassBg = palette.chromeSurface.withValues(alpha: 0.78);
    final glassBorder = palette.border.withValues(alpha: 0.85);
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
                    color: glassBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: glassBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.landscape_rounded,
                        color: palette.accent,
                        size: narrow ? 14 : 16,
                      ),
                      SizedBox(width: narrow ? 4 : 6),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.ink,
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
                        .withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: (widget.hardModeBroken
                              ? Colors.amber
                              : const Color(0xFFEF4444))
                          .withValues(alpha: 0.65),
                    ),
                  ),
                  child: Icon(
                    widget.hardModeBroken
                        ? Icons.warning_amber_rounded
                        : Icons.lock_rounded,
                    color: widget.hardModeBroken
                        ? Colors.amber
                        : const Color(0xFFDC2626),
                    size: 14,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: narrow ? 3 : 5,
            vertical: 2,
          ),
          decoration: BoxDecoration(
            color: glassBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: glassBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const Key('horizon_palette_btn'),
                tooltip: 'تغيير مشهد الأفق',
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: _paletteOpen
                    ? IconButton.styleFrom(
                        backgroundColor: palette.accent.withValues(alpha: 0.20),
                        foregroundColor: palette.accent,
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
                  color: _paletteOpen ? palette.accent : palette.inkMuted,
                  size: iconSize,
                ),
              ),
              if (widget.onCycleRotation != null)
                FocusRotationButton(
                  key: const Key('horizon_rotate_btn'),
                  mode: widget.rotationMode,
                  rotatedIsLandscape: widget.rotatedIsLandscape,
                  onPressed: () {
                    _revealChrome();
                    widget.onCycleRotation!();
                  },
                  activeColor: palette.accent,
                  mutedColor: palette.inkMuted,
                  narrow: narrow,
                ),
              IconButton(
                key: const Key('horizon_to_flip_btn'),
                tooltip: 'ساعة القلاب (Flip Clock)',
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: compactStyle,
                onPressed: () {
                  HapticService.select();
                  widget.onSwitchToFlipClock();
                },
                icon: Icon(
                  Icons.flip_rounded,
                  color: palette.inkMuted,
                  size: iconSize,
                ),
              ),
              IconButton(
                key: const Key('horizon_exit_btn'),
                tooltip: 'العودة للمؤقت الدائري',
                padding: compactPadding,
                constraints: compactConstraints,
                visualDensity: compactDensity,
                style: compactStyle,
                onPressed: () {
                  HapticService.select();
                  widget.onExitHorizonView();
                },
                icon: Icon(
                  Icons.donut_large_rounded,
                  color: palette.inkMuted,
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
                    color: palette.inkMuted,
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
                    color: palette.inkMuted,
                    size: iconSize,
                  ),
                )
              else
                TextButton.icon(
                  onPressed: () {
                    _revealChrome();
                    widget.onEndSession();
                  },
                  icon: Icon(
                    Icons.close_rounded,
                    color: palette.inkMuted,
                    size: 18,
                  ),
                  label: Text(
                    widget.endLabel,
                    style: TextStyle(color: palette.inkMuted),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _themeSwatchBar(HorizonPalette activePalette) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: activePalette.chromeSurface.withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: activePalette.border),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final theme in HorizonTheme.values)
                _swatchItem(theme, activePalette),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swatchItem(HorizonTheme theme, HorizonPalette activePalette) {
    final selected = theme == widget.horizonTheme;
    return Semantics(
      label: theme.labelAr,
      selected: selected,
      button: true,
      child: Tooltip(
        message: theme.labelAr,
        child: InkWell(
          key: Key('horizon_theme_${theme.key}'),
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
                    color: selected ? activePalette.accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.swatchColor,
                    border: Border.all(
                      color: theme == HorizonTheme.amoledNight
                          ? Colors.white.withValues(alpha: 0.55)
                          : Colors.black.withValues(alpha: 0.16),
                      width: 0.9,
                    ),
                  ),
                  child: theme == HorizonTheme.amoledNight
                      ? const Center(
                          child: Icon(
                            Icons.nights_stay_rounded,
                            size: 9,
                            color: Colors.white,
                          ),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomChrome(HorizonPalette palette, {required bool showMeta}) {
    final glassBg = palette.chromeSurface.withValues(alpha: 0.86);
    final glassBorder = palette.border.withValues(alpha: 0.85);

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
              style: TextButton.styleFrom(
                backgroundColor: glassBg,
                foregroundColor: palette.ink,
              ),
              onPressed: widget.onExitRemoteView,
              child: const Text('العودة للرئيسية'),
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
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: glassBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: glassBorder),
                ),
                child: FocusRoundsIndicator(
                  onStartNewSet: widget.onStartNewSet,
                  focusDoneInCycle: widget.focusDoneInCycle,
                  totalRounds: widget.settings.pomodoroRounds,
                  activeColor: palette.accent,
                  inactiveColor: palette.inkMuted.withValues(alpha: 0.35),
                  labelColor: palette.ink,
                ),
              ),
              _subtaskChip(palette, glassBg, glassBorder),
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
                icon: Icon(Icons.refresh, color: palette.ink),
                tooltip: 'إعادة ضبط',
                style: IconButton.styleFrom(
                  backgroundColor: glassBg,
                  side: BorderSide(color: glassBorder),
                ),
              ),
              const SizedBox(width: 16),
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
                  backgroundColor: palette.accent,
                  foregroundColor: palette.accentOn,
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
              const SizedBox(width: 16),
              IconButton.outlined(
                onPressed: () {
                  _revealChrome();
                  widget.onSaveSession();
                },
                icon: Icon(Icons.bookmark_add_outlined, color: palette.ink),
                tooltip: 'حفظ في الجورنال',
                style: IconButton.styleFrom(
                  backgroundColor: glassBg,
                  side: BorderSide(color: glassBorder),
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

  Widget _subtaskChip(
    HorizonPalette palette,
    Color glassBg,
    Color glassBorder,
  ) {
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
              color: glassBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: glassBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.checklist_rounded, color: palette.accent, size: 15),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: Text(
                    _subtaskLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: palette.inkMuted,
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
            icon: Icon(Icons.done_all_rounded, color: palette.accent, size: 15),
            label: Text(
              'خلصتها',
              style: TextStyle(
                color: palette.ink,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: TextButton.styleFrom(
              backgroundColor: glassBg,
              side: BorderSide(color: glassBorder),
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
