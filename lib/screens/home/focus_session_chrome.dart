import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../services/haptic_service.dart';
import '../../services/sound_service.dart';

/// Display label for the currently selected goal/subtask chip, or null when
/// neither is selected.
String? focusSubtaskLabel(Goal? selectedGoal, GoalMilestone? selectedMilestone) {
  if (selectedMilestone != null) {
    return selectedGoal != null
        ? '${selectedGoal.title} • ${selectedMilestone.text}'
        : selectedMilestone.text;
  }
  return selectedGoal?.title;
}

/// Blocks back-navigation during an active Hard Mode focus session with the
/// shared warning feedback.
class HardModePopGuard extends StatelessWidget {
  const HardModePopGuard({
    super.key,
    required this.blockPop,
    required this.child,
  });

  final bool blockPop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !blockPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && blockPop) {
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
      child: child,
    );
  }
}

/// Gentle minute-based pixel shift to reduce OLED burn-in on AMOLED focus views.
class OledBurnInShift extends StatelessWidget {
  const OledBurnInShift({
    super.key,
    required this.remainingSec,
    this.enabled = true,
    this.offsets = defaultOffsets,
    required this.child,
  });

  static const List<Alignment> defaultOffsets = <Alignment>[
    Alignment(0.0, -0.18),
    Alignment(0.08, -0.04),
    Alignment(-0.08, 0.08),
    Alignment(0.06, 0.16),
    Alignment(-0.06, -0.10),
  ];

  final int remainingSec;
  final bool enabled;
  final List<Alignment> offsets;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final alignment = enabled && offsets.isNotEmpty
        ? offsets[(remainingSec.abs() ~/ 60) % offsets.length]
        : Alignment.center;
    return AnimatedAlign(
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeInOut,
      alignment: alignment,
      child: child,
    );
  }
}

/// Progress dots + Arabic round label (`جولة X من Y`).
///
/// When [onStartNewSet] is given the whole strip becomes a control that starts
/// a fresh set (#171). It is drawn as a pill with a caret so it reads as
/// something to press: a tappable label that looks like a label is a trap, and
/// the round indicator was plain text before this.
class FocusRoundsIndicator extends StatelessWidget {
  const FocusRoundsIndicator({
    super.key,
    required this.focusDoneInCycle,
    required this.totalRounds,
    required this.activeColor,
    required this.inactiveColor,
    required this.labelColor,
    this.onStartNewSet,
    this.currentRoundOverride,
  });

  final int focusDoneInCycle;
  final int totalRounds;
  final Color activeColor;
  final Color inactiveColor;
  final Color labelColor;

  /// Opens the "start a new set" action. Null makes the strip read-only.
  final VoidCallback? onStartNewSet;

  /// The round to show when the surface computes it itself, which the
  /// full-screen views do because a break still belongs to the round that just
  /// finished.
  final int? currentRoundOverride;

  @override
  Widget build(BuildContext context) {
    final safeTotal = totalRounds <= 0 ? 4 : totalRounds;
    final currentRound =
        currentRoundOverride ?? (focusDoneInCycle % safeTotal) + 1;
    final activeIdx = currentRound - 1;
    final dots = <Widget>[
      for (var i = 0; i < safeTotal; i++) ...[
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: i == activeIdx ? 16 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: i <= activeIdx ? activeColor : inactiveColor,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        if (i < safeTotal - 1) const SizedBox(width: 4),
      ],
    ];
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'جولة $currentRound من $safeTotal',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: labelColor,
          ),
        ),
        if (onStartNewSet != null) ...[
          const SizedBox(width: 3),
          Icon(Icons.expand_more_rounded, size: 14, color: labelColor),
        ],
        const SizedBox(width: 8),
        ...dots,
      ],
    );
    if (onStartNewSet == null) return label;
    return Semantics(
      button: true,
      label: 'جولة $currentRound من $safeTotal — ابدأ مجموعة جديدة',
      child: Tooltip(
        message: 'ابدأ مجموعة جديدة',
        child: InkWell(
          onTap: onStartNewSet,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: inactiveColor.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(20),
            ),
            child: label,
          ),
        ),
      ),
    );
  }
}

/// Three-state screen rotation cycle for full-screen focus views on mobile.
enum FocusRotationMode {
  auto,
  forceRotated,
  locked;

  String statusLabel({required bool rotatedIsLandscape}) {
    switch (this) {
      case FocusRotationMode.auto:
        return 'التدوير التلقائي مفعّل';
      case FocusRotationMode.forceRotated:
        return rotatedIsLandscape
            ? 'تم التدوير بالعرض — اضغط مرة أخرى للقفل'
            : 'تم التدوير طولياً — اضغط مرة أخرى للقفل';
      case FocusRotationMode.locked:
        return 'تم قفل التدوير 🔒 — اضغط مجدداً للتلقائي';
    }
  }

  String tooltip({required bool rotatedIsLandscape}) {
    switch (this) {
      case FocusRotationMode.auto:
        return 'تدوير الشاشة';
      case FocusRotationMode.forceRotated:
        return 'قفل التدوير على هذا الاتجاه';
      case FocusRotationMode.locked:
        return 'فك قفل التدوير والعودة للتلقائي';
    }
  }

  IconData icon({required bool rotatedIsLandscape}) {
    switch (this) {
      case FocusRotationMode.auto:
        return Icons.screen_rotation_rounded;
      case FocusRotationMode.forceRotated:
        return rotatedIsLandscape
            ? Icons.stay_current_landscape_rounded
            : Icons.stay_current_portrait_rounded;
      case FocusRotationMode.locked:
        return Icons.screen_lock_rotation_rounded;
    }
  }
}

/// Shared 3-state rotation / lock button used by Flip Clock and Horizon View.
class FocusRotationButton extends StatelessWidget {
  const FocusRotationButton({
    super.key,
    required this.mode,
    required this.rotatedIsLandscape,
    required this.onPressed,
    required this.activeColor,
    required this.mutedColor,
    this.narrow = false,
  });

  final FocusRotationMode mode;
  final bool rotatedIsLandscape;
  final VoidCallback onPressed;
  final Color activeColor;
  final Color mutedColor;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final isActive = mode != FocusRotationMode.auto;
    final isLocked = mode == FocusRotationMode.locked;
    final iconSize = narrow ? 18.0 : 20.0;
    final padding = narrow ? const EdgeInsets.all(4) : null;
    final minSize = narrow ? const Size(32, 32) : null;
    final constraints = narrow
        ? const BoxConstraints(minWidth: 32, minHeight: 32)
        : null;

    return IconButton(
      tooltip: mode.tooltip(rotatedIsLandscape: rotatedIsLandscape),
      padding: padding,
      constraints: constraints,
      visualDensity: narrow ? VisualDensity.compact : null,
      style: IconButton.styleFrom(
        backgroundColor: isLocked
            ? activeColor.withValues(alpha: 0.28)
            : (isActive ? activeColor.withValues(alpha: 0.18) : null),
        side: isLocked
            ? BorderSide(color: activeColor.withValues(alpha: 0.72), width: 1)
            : (isActive
                  ? BorderSide(
                      color: activeColor.withValues(alpha: 0.42),
                      width: 1,
                    )
                  : null),
        foregroundColor: isActive ? activeColor : mutedColor,
        tapTargetSize: narrow ? MaterialTapTargetSize.shrinkWrap : null,
        minimumSize: minSize,
        padding: padding,
      ),
      onPressed: onPressed,
      icon: Icon(
        mode.icon(rotatedIsLandscape: rotatedIsLandscape),
        color: isActive ? activeColor : mutedColor,
        size: iconSize,
      ),
    );
  }
}

/// Floating transient status pill announcing rotation / lock mode changes.
class FocusRotationStatusPill extends StatelessWidget {
  const FocusRotationStatusPill({
    super.key,
    required this.message,
    required this.surfaceColor,
    required this.borderColor,
    required this.inkColor,
    required this.icon,
  });

  final String? message;
  final Color surfaceColor;
  final Color borderColor;
  final Color inkColor;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.18),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: message == null
            ? const SizedBox.shrink(key: ValueKey('rotation_pill_empty'))
            : Container(
                key: const Key('focus_rotation_status_pill'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: borderColor),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.14),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: inkColor),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        message!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: inkColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
