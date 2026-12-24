import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../platform/platform_capabilities.dart';
import '../../services/haptic_service.dart';
import '../../services/pomodoro_service.dart';
import '../../services/sound_service.dart';
import '../../widgets/saaty_lottie.dart';

/// Formats a second count as mm:ss for the cinema timer.
String formatSec(int totalSec) {
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  if (h > 0) {
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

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
  final PlatformCapabilities caps;
  final Widget clockPill;
  final Widget aodView;
  final VoidCallback onToggleClockAndBattery;
  final ValueChanged<bool> onSetOledAodMode;
  final VoidCallback onNotifyFloatingTimer;
  final VoidCallback onRequestStopOrPause;
  final VoidCallback onOpenGoalMilestonePicker;
  final VoidCallback onReset;
  final VoidCallback onCancelSession;
  final VoidCallback onSaveSession;
  final VoidCallback? onMinimizeTimer;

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
    required this.caps,
    required this.clockPill,
    required this.aodView,
    required this.onToggleClockAndBattery,
    required this.onSetOledAodMode,
    required this.onNotifyFloatingTimer,
    required this.onRequestStopOrPause,
    required this.onOpenGoalMilestonePicker,
    required this.onReset,
    required this.onCancelSession,
    required this.onSaveSession,
    required this.onMinimizeTimer,
  });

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
                        Container(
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
                              Text(
                                label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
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
                          tooltip: caps.supportsBatteryLevel
                              ? (showClockAndBattery
                                    ? 'إخفاء الساعة ونسبة البطارية'
                                    : 'إظهار الساعة ونسبة البطارية')
                              : (showClockAndBattery
                                    ? 'إخفاء الساعة'
                                    : 'إظهار الساعة'),
                          onPressed: () {
                            HapticService.tap();
                            onToggleClockAndBattery();
                          },
                          icon: Icon(
                            caps.supportsBatteryLevel
                                ? (showClockAndBattery
                                      ? Icons.battery_std_rounded
                                      : Icons.battery_unknown_rounded)
                                : (showClockAndBattery
                                      ? Icons.access_time_filled_rounded
                                      : Icons.access_time_rounded),
                            color: showClockAndBattery
                                ? const Color(0xFF34D399)
                                : Colors.white54,
                            size: 20,
                          ),
                        ),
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
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onOpenGoalMilestonePicker(),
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
                                selectedMilestone != null
                                    ? 'الخطوة: ${selectedMilestone!.text}'
                                    : (selectedGoal != null
                                          ? 'اختر خطوة فرعية'
                                          : 'ربط بهدف وخطوة فرعية'),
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton.outlined(
                          onPressed: onReset,
                          icon: const Icon(
                            Icons.refresh,
                            color: Colors.white70,
                          ),
                          tooltip: 'إعادة ضبط',
                          style: IconButton.styleFrom(
                            side: BorderSide(
                              color: Colors.white.withOpacity(0.25),
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        FilledButton.icon(
                          onPressed: onRequestStopOrPause,
                          icon: Icon(
                            running
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          label: Text(running ? 'إيقاف مؤقت' : 'متابعة'),
                          style: FilledButton.styleFrom(
                            backgroundColor: teal,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 28,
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
                            side: BorderSide(
                              color: Colors.white.withOpacity(0.25),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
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
