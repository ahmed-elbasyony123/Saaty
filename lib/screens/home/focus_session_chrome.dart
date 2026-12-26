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
class FocusRoundsIndicator extends StatelessWidget {
  const FocusRoundsIndicator({
    super.key,
    required this.focusDoneInCycle,
    required this.totalRounds,
    required this.activeColor,
    required this.inactiveColor,
    required this.labelColor,
  });

  final int focusDoneInCycle;
  final int totalRounds;
  final Color activeColor;
  final Color inactiveColor;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    final safeTotal = totalRounds <= 0 ? 4 : totalRounds;
    final currentRound = (focusDoneInCycle % safeTotal) + 1;
    final activeIdx = currentRound - 1;
    return Row(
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
        const SizedBox(width: 8),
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
      ],
    );
  }
}
