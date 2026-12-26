import 'package:flutter/material.dart';

import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';
import '../saaty_flip_clock.dart';

/// The hero card of the desktop home screen: the live countdown, the task, and
/// the controls, laid out the way the approved mockup fixes them.
///
/// It is presentational on purpose: the shell passes the numbers and the
/// callbacks, so the same card can sit in Home, in the cinema view, or behind
/// Mini Mode later without owning any timer state.
/// A goal the timer card can switch to in place.
class DesktopTimerGoal {
  const DesktopTimerGoal({required this.id, required this.label});

  final String id;
  final String label;
}

class DesktopTimerCard extends StatefulWidget {
  const DesktopTimerCard({
    super.key,
    required this.phaseLabel,
    required this.sessionLabel,
    required this.remaining,
    this.clockLabel = 'متبقي',
    required this.taskName,
    required this.meta,
    required this.progress,
    required this.isRunning,
    this.stepIndex = 0,
    this.stepCount = 0,
    this.onToggle,
    this.primaryLabel,
    this.onEnd,
    this.endLabel,
    this.onShortBreak,
    this.onMinimize,
    this.onOpenTask,
    this.hint,
    this.goals = const [],
    this.currentGoalId,
    this.onGoalChanged,
    this.onTaskChanged,
    this.isRemoteControlled = false,
    this.crossDeviceBanner,
    this.flipClockMode = false,
    this.flipClockTheme = FlipClockTheme.app,
    this.onToggleFlipClock,
    this.onOpenFlipClockFullScreen,
    this.onOpenHorizonFullScreen,
    this.footerChips,
  });

  /// e.g. "جلسة تركيز".
  final String phaseLabel;

  /// e.g. "جلسة 3 من 4"; hidden when null.
  final String? sessionLabel;

  /// The countdown, already formatted: "08:12", or "+04:31" once the session
  /// has run past its end.
  final String remaining;

  /// What the clock is counting towards. Past zero the same number is time
  /// added, so the caller passes 'إضافي' instead of 'متبقي'.
  final String clockLabel;

  final String taskName;

  /// e.g. "25 دقيقة · بدأت 23:29".
  final String meta;

  /// 0 to 1 around the ring.
  final double progress;

  final bool isRunning;

  /// Which of the session's steps is running, for the dot row.
  final int stepIndex;
  final int stepCount;

  final VoidCallback? onToggle;
  final String? primaryLabel;
  final VoidCallback? onEnd;
  final String? endLabel;
  final VoidCallback? onShortBreak;
  final VoidCallback? onMinimize;
  final VoidCallback? onOpenTask;

  /// The keyboard hint line under the dots.
  final String? hint;

  /// The goals the card can switch to without leaving a running session.
  final List<DesktopTimerGoal> goals;

  final String? currentGoalId;

  /// Called with the chosen goal id, or null for "no goal".
  final ValueChanged<String?>? onGoalChanged;

  /// Called with the edited task name when the user commits it.
  final ValueChanged<String>? onTaskChanged;

  /// True while another device owns this session (follower or yielded).
  /// Hides start/pause/end controls so the user cannot accidentally mutate it.
  final bool isRemoteControlled;

  /// Optional cross-device banner/actions rendered below the card controls
  /// (or in place of them when [isRemoteControlled] is true).
  final Widget? crossDeviceBanner;

  /// When true, renders the mechanical Flip Clock instead of the circular ring.
  final bool flipClockMode;

  /// Active theme used when [flipClockMode] is true.
  final FlipClockTheme flipClockTheme;

  /// Optional callback to toggle between the circular ring and Flip Clock.
  final VoidCallback? onToggleFlipClock;

  /// Optional callback to launch the full-screen Flip Clock view.
  final VoidCallback? onOpenFlipClockFullScreen;

  /// Optional callback to launch the full-screen Horizon Focus View.
  final VoidCallback? onOpenHorizonFullScreen;

  /// Optional platform-gated chips (e.g. Android tablet Hard Mode and
  /// Flip to Focus controls) rendered under the timer metadata.
  final Widget? footerChips;

  @override
  State<DesktopTimerCard> createState() => _DesktopTimerCardState();
}

/// One entry in the card's goal menu.
///
/// The menu needs a real value for «بدون هدف», and a null item value cannot do
/// that job: [PopupMenuButton] reads a null value as a cancel, closes the menu
/// and never calls `onSelected`, so the goal could not be cleared at all
/// (#108). This wrapper owns a value for "no goal", and the boundary translates
/// it back to the null the rest of the app speaks.
class _GoalChoice {
  const _GoalChoice(this.goalId);

  final String? goalId;
}

class _DesktopTimerCardState extends State<DesktopTimerCard> {
  late final TextEditingController _task = TextEditingController(
    text: widget.taskName,
  );

  /// True while the field holds text the card has not saved yet, so the save
  /// affordance only appears when there is something to save.
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _task.addListener(_onTaskTyped);
  }

  void _onTaskTyped() {
    final dirty = _task.text.trim() != widget.taskName;
    if (dirty != _dirty) setState(() => _dirty = dirty);
  }

  @override
  void didUpdateWidget(covariant DesktopTimerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A task renamed elsewhere, or a new session, must show here too, unless
    // the user is mid-edit in this field.
    if (oldWidget.taskName != widget.taskName && !_task.selection.isValid) {
      _task.text = widget.taskName;
    }
  }

  @override
  void dispose() {
    _task.removeListener(_onTaskTyped);
    _task.dispose();
    super.dispose();
  }

  void _commitTask() {
    final text = _task.text.trim();
    if (text.isEmpty || text == widget.taskName) return;
    widget.onTaskChanged?.call(text);
  }

  /// The task name and the goal are edited inside the card: a running session
  /// must never send the user to another screen to rename it or re-file it.
  Widget _taskEditor(SaatyPalette palette) {
    if (widget.onTaskChanged == null) {
      return Text(
        widget.taskName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: SaatyType.headingStyle(palette.inkPrimary, size: 16),
      );
    }
    return TextField(
      controller: _task,
      textAlign: TextAlign.center,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _commitTask(),
      onTapOutside: (_) {
        _commitTask();
        FocusScope.of(context).unfocus();
      },
      style: SaatyType.headingStyle(palette.inkPrimary, size: 16),
      decoration: InputDecoration(
        isDense: true,
        hintText: 'ما الذي تعمل عليه؟',
        hintStyle: SaatyType.bodyStyle(palette.inkTertiary, size: 14),
        filled: false,
        border: InputBorder.none,
        suffixIcon: _dirty
            ? IconButton(
                tooltip: 'حفظ المهمة',
                icon: Icon(Icons.check, size: 16, color: palette.accent),
                onPressed: _commitTask,
              )
            : null,
      ),
    );
  }

  Widget _goalPicker(SaatyPalette palette) {
    final current = widget.goals
        .where((g) => g.id == widget.currentGoalId)
        .map((g) => g.label)
        .firstOrNull;
    return PopupMenuButton<_GoalChoice>(
      tooltip: 'اختر الهدف',
      onSelected: (choice) => widget.onGoalChanged?.call(choice.goalId),
      itemBuilder: (context) => [
        for (final goal in widget.goals)
          PopupMenuItem<_GoalChoice>(
            value: _GoalChoice(goal.id),
            child: Text(goal.label),
          ),
        const PopupMenuItem<_GoalChoice>(
          value: _GoalChoice(null),
          child: Text('بدون هدف'),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: palette.sidebar,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: palette.border, width: SaatyShape.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.flag_outlined, size: 13, color: palette.inkTertiary),
            const SizedBox(width: 6),
            Text(
              current ?? 'بدون هدف',
              style: SaatyType.bodyStyle(palette.inkSecondary, size: 11.5),
            ),
            Icon(Icons.expand_more, size: 14, color: palette.inkTertiary),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    final metrics = SaatyPaletteScope.metricsOf(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
        border: Border.all(color: palette.border, width: SaatyShape.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                widget.phaseLabel,
                style: SaatyType.headingStyle(palette.inkPrimary, size: 15),
              ),
              const Spacer(),
              if (widget.sessionLabel != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    widget.sessionLabel!,
                    style: SaatyType.bodyStyle(palette.accentText, size: 11),
                  ),
                ),
              if (widget.onToggleFlipClock != null) ...[
                if (widget.sessionLabel != null) const SizedBox(width: 8),
                Tooltip(
                  message: widget.flipClockMode
                      ? 'المؤقت الدائري'
                      : 'ساعة القلاب (Flip Clock)',
                  child: SizedBox(
                    key: const Key('desktop_flip_clock_toggle_btn'),
                    width: 34,
                    height: 30,
                    child: Material(
                      color: widget.flipClockMode
                          ? palette.accent.withValues(alpha: 0.14)
                          : palette.sidebar,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: widget.onToggleFlipClock,
                        child: Icon(
                          widget.flipClockMode
                              ? Icons.donut_large_rounded
                              : Icons.flip_rounded,
                          size: 16,
                          color: widget.flipClockMode
                              ? palette.accent
                              : palette.inkTertiary,
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.flipClockMode &&
                    widget.onOpenFlipClockFullScreen != null) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: 'فتح ساعة القلاب بملء الشاشة',
                    child: SizedBox(
                      key: const Key('desktop_flip_clock_fullscreen_btn'),
                      width: 34,
                      height: 30,
                      child: Material(
                        color: palette.sidebar,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: widget.onOpenFlipClockFullScreen,
                          child: Icon(
                            Icons.fullscreen_rounded,
                            size: 18,
                            color: palette.inkSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
              if (widget.onOpenHorizonFullScreen != null) ...[
                const SizedBox(width: 6),
                Tooltip(
                  message: 'وضع الأفق الهادئ بملء الشاشة',
                  child: SizedBox(
                    key: const Key('desktop_horizon_open_btn'),
                    width: 34,
                    height: 30,
                    child: Material(
                      color: palette.sidebar,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: widget.onOpenHorizonFullScreen,
                        child: Icon(
                          Icons.landscape_rounded,
                          size: 17,
                          color: palette.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Center(
            child: widget.flipClockMode
                ? _flipClock(palette, metrics)
                : _ring(palette, metrics),
          ),
          const SizedBox(height: 16),
          _taskEditor(palette),
          const SizedBox(height: 6),
          if (widget.goals.isNotEmpty || widget.onGoalChanged != null) ...[
            Center(child: _goalPicker(palette)),
            const SizedBox(height: 4),
          ],
          Text(
            widget.meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: SaatyType.bodyStyle(palette.inkTertiary, size: 11.5),
          ),
          if (widget.stepCount > 0) ...[
            const SizedBox(height: 10),
            Center(child: _steps(palette)),
          ],
          if (widget.hint != null) ...[
            const SizedBox(height: 8),
            Text(
              widget.hint!,
              textAlign: TextAlign.center,
              style: SaatyType.bodyStyle(palette.inkTertiary, size: 10.5),
            ),
          ],
          if (widget.footerChips != null) ...[
            const SizedBox(height: 10),
            Center(child: widget.footerChips!),
          ],
          const SizedBox(height: 14),
          if (widget.isRemoteControlled) ...[
            if (widget.crossDeviceBanner != null) widget.crossDeviceBanner!,
          ] else ...[
            FilledButton(
              onPressed: widget.onToggle,
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: palette.accentOn,
                minimumSize: const Size.fromHeight(42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
                ),
              ),
              child: Text(
                widget.primaryLabel ??
                    (widget.isRunning ? 'إيقاف مؤقت' : 'ابدأ بومودورو'),
                style: SaatyType.labelStyle(palette.accentOn, size: 14),
              ),
            ),
            if (widget.onEnd != null || widget.onShortBreak != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  if (widget.onEnd != null)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: widget.onEnd,
                        style: _secondary(palette),
                        child: Text(
                          widget.endLabel ?? 'إنهاء الجلسة',
                          style: SaatyType.labelStyle(
                            palette.inkSecondary,
                            size: 13,
                          ),
                        ),
                      ),
                    ),
                  if (widget.onEnd != null && widget.onShortBreak != null)
                    const SizedBox(width: 10),
                  if (widget.onShortBreak != null)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: widget.onShortBreak,
                        style: _secondary(palette),
                        child: Text(
                          'راحة قصيرة',
                          style: SaatyType.labelStyle(
                            palette.inkSecondary,
                            size: 13,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (widget.crossDeviceBanner != null) ...[
              const SizedBox(height: 8),
              widget.crossDeviceBanner!,
            ],
          ],
          if (widget.onOpenTask != null || widget.onMinimize != null) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.onOpenTask != null)
                  _roundAction(
                    palette,
                    icon: Icons.menu,
                    tooltip: 'المهمة الحالية',
                    onPressed: widget.onOpenTask,
                  ),
                if (widget.onOpenTask != null && widget.onMinimize != null)
                  const SizedBox(width: 10),
                if (widget.onMinimize != null)
                  _roundAction(
                    palette,
                    icon: Icons.picture_in_picture_alt_rounded,
                    tooltip: 'الوضع المصغّر',
                    onPressed: widget.onMinimize,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  ButtonStyle _secondary(SaatyPalette palette) => OutlinedButton.styleFrom(
    side: BorderSide(color: palette.border, width: SaatyShape.hairline),
    minimumSize: const Size.fromHeight(38),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
    ),
  );

  Widget _roundAction(
    SaatyPalette palette, {
    required IconData icon,
    required String tooltip,
    VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 34,
        height: 30,
        child: Material(
          color: palette.sidebar,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onPressed,
            child: Icon(icon, size: 15, color: palette.inkTertiary),
          ),
        ),
      ),
    );
  }

  Widget _flipClock(SaatyPalette palette, SaatyMetrics metrics) {
    return SizedBox(
      height: metrics.timerRingSize,
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SaatyFlipClock.fromFormatted(
                formatted: widget.remaining,
                progress: widget.progress,
                showProgressBar: true,
                flipTheme: widget.flipClockTheme,
                maxTileHeight: (metrics.timerRingSize - 42).clamp(110.0, 195.0),
                maxTileWidth: 175,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.clockLabel,
            style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
          ),
        ],
      ),
    );
  }

  Widget _ring(SaatyPalette palette, SaatyMetrics metrics) {
    final size = metrics.timerRingSize;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: widget.progress.clamp(0, 1),
              strokeWidth: size >= 240 ? 7 : 6,
              backgroundColor: palette.track,
              valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.remaining,
                textDirection: TextDirection.ltr,
                style: SaatyType.clockStyle(
                  palette.inkPrimary,
                  size: metrics.countdownFontSize,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.clockLabel,
                style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _steps(SaatyPalette palette) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < widget.stepCount; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Container(
            width: i == widget.stepIndex ? 18 : 12,
            height: 4,
            decoration: BoxDecoration(
              color: i <= widget.stepIndex ? palette.accent : palette.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ],
    );
  }
}
