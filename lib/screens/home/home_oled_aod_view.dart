import 'package:flutter/material.dart';

import '../../services/haptic_service.dart';
import '../../services/pomodoro_service.dart';
import '../../widgets/saaty_flip_clock.dart';

/// Full-screen AMOLED always-on display for the running focus session.
class HomeOledAodView extends StatelessWidget {
  final int remainingSec;
  final PomodoroPhase phase;
  final bool effectiveHardMode;
  final bool flipClockMode;
  final String taskText;
  final VoidCallback onExit;

  const HomeOledAodView({
    super.key,
    required this.remainingSec,
    required this.phase,
    required this.effectiveHardMode,
    this.flipClockMode = false,
    required this.taskText,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    const offsets = <Alignment>[
      Alignment(0.0, -0.18),
      Alignment(0.08, -0.04),
      Alignment(-0.08, 0.08),
      Alignment(0.06, 0.16),
      Alignment(-0.06, -0.10),
    ];
    final shiftIdx = (remainingSec ~/ 60) % offsets.length;
    final label = PomodoroService.phaseLabelArabic(phase);
    final taskText = this.taskText;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          onExit();
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () {
          HapticService.tap();
          onExit();
        },
        child: Container(
          color: Colors.black,
          width: double.infinity,
          height: double.infinity,
          child: SafeArea(
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 1400),
              curve: Curves.easeInOut,
              alignment: offsets[shiftIdx],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: const Color(0xFF14B8A6).withOpacity(0.55),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (flipClockMode)
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 380,
                          maxHeight: 200,
                        ),
                        child: SaatyFlipClock.fromSeconds(
                          remainingSec: remainingSec,
                          phaseBadge: null,
                          showProgressBar: false,
                          amoledDim: true,
                          flipTheme: FlipClockTheme.amoled,
                          maxTileHeight: 190,
                          maxTileWidth: 170,
                        ),
                      )
                    else
                      Text(
                        PomodoroService.formatClock(remainingSec),
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.62),
                          fontSize: 72,
                          fontWeight: FontWeight.w300,
                          letterSpacing: 3,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    if (taskText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        taskText,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.38),
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    if (effectiveHardMode && phase == PomodoroPhase.focus) ...[
                      const SizedBox(height: 10),
                      Icon(
                        Icons.lock_rounded,
                        size: 16,
                        color: Colors.white.withOpacity(0.28),
                      ),
                    ],
                    const SizedBox(height: 28),
                    Text(
                      'اضغط مرتين للخروج من وضع OLED',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.22),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
