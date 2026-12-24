import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../platform/platform_capabilities.dart';
import '../../services/haptic_service.dart';
import '../../services/sound_service.dart';

/// Hero card for the period the user is in right now.
class HomeCurrentPeriodCard extends StatelessWidget {
  final AppSettings settings;
  final PlatformCapabilities caps;
  final bool hardMode;
  final bool supportsHardMode;
  final Goal? selectedGoal;
  final GoalMilestone? selectedMilestone;
  final TextEditingController taskController;
  final ValueChanged<String> onTaskChanged;
  final void Function({int? hour, String? prefillText, String? prefillGoalId})
  onOpenCheckin;
  final VoidCallback onOpenGoalMilestonePicker;
  final VoidCallback onOpenManualPomodoroSheet;
  final VoidCallback onStartPomodoro;
  final ValueChanged<bool> onHardModeChanged;
  final int currentSlot;
  final int currentSpan;
  final int minutesLeftInSlot;
  final List<JournalEntry> currentEntry;

  const HomeCurrentPeriodCard({
    super.key,
    required this.settings,
    required this.caps,
    required this.hardMode,
    required this.supportsHardMode,
    required this.selectedGoal,
    required this.selectedMilestone,
    required this.taskController,
    required this.onTaskChanged,
    required this.onOpenCheckin,
    required this.onOpenGoalMilestonePicker,
    required this.onOpenManualPomodoroSheet,
    required this.onStartPomodoro,
    required this.onHardModeChanged,
    required this.currentSlot,
    required this.currentSpan,
    required this.minutesLeftInSlot,
    required this.currentEntry,
  });

  static String _pendingLabel(int minutesLeft) {
    if (minutesLeft <= 1) return 'لسه متسجّلتش — فاضلة دقيقة واحدة';
    if (minutesLeft == 2) return 'لسه متسجّلتش — فاضل دقيقتين';
    if (minutesLeft > 60) {
      final hours = minutesLeft ~/ 60;
      final rest = minutesLeft % 60;
      final hoursText = hours == 1 ? 'ساعة' : (hours == 2 ? 'ساعتين' : '$hours ساعات');
      return rest == 0
          ? 'لسه متسجّلتش — فاضل $hoursText'
          : 'لسه متسجّلتش — فاضل $hoursText و$rest دقيقة';
    }
    return 'لسه متسجّلتش — فاضل $minutesLeft دقيقة';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cs.primary, cs.primary.withOpacity(0.82)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'الفترة الحالية',
            style: TextStyle(
              color: cs.onPrimary.withOpacity(0.85),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(
                  formatSlotRangeArabic(currentSlot, currentSpan),
                  style: TextStyle(
                    color: cs.onPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Icon(
                currentEntry.isNotEmpty
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked,
                color: cs.onPrimary,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            currentEntry.isNotEmpty
                ? 'مسجّلة ✓ ${currentEntry.first.text}'
                : _pendingLabel(minutesLeftInSlot),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: cs.onPrimary.withOpacity(0.9),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'المهمة التي تعمل عليها الآن',
            style: TextStyle(
              color: cs.onPrimary.withOpacity(0.9),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: taskController,
            onChanged: (v) {
              HapticService.select();
              onTaskChanged(v);
            },
            style: TextStyle(color: cs.onPrimary),
            decoration: InputDecoration(
              hintText: 'اكتب مهمتك الحالية...',
              hintStyle: TextStyle(
                color: cs.onPrimary.withOpacity(0.6),
                fontSize: 13,
              ),
              isDense: true,
              filled: true,
              fillColor: Colors.white.withOpacity(0.14),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    HapticService.tap();
                    onOpenCheckin(hour: currentSlot);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.onPrimary,
                    foregroundColor: cs.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: const Text(
                    'سجّل الآن',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onStartPomodoro,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: cs.onPrimary,
                    side: BorderSide(color: cs.onPrimary.withOpacity(0.7)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: const Text(
                    'ابدأ بومودورو',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () => onOpenGoalMilestonePicker(),
                  style: TextButton.styleFrom(
                    foregroundColor: cs.onPrimary,
                    backgroundColor: Colors.white.withOpacity(0.14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.flag_outlined, size: 16),
                  label: Text(
                    selectedMilestone != null
                        ? '${selectedGoal!.title} • ${selectedMilestone!.text}'
                        : (selectedGoal != null
                              ? selectedGoal!.title
                              : 'اختر هدف/خطوة'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () => onOpenManualPomodoroSheet(),
                style: TextButton.styleFrom(
                  foregroundColor: cs.onPrimary,
                  backgroundColor: Colors.white.withOpacity(0.14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.add_task_rounded, size: 16),
                label: const Text(
                  'إضافة جلسة يدوياً',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (supportsHardMode)
                FilterChip(
                  selected: hardMode,
                  onSelected: (v) {
                    HapticService.select();
                    SoundService.select();
                    onHardModeChanged(v);
                  },
                  avatar: Icon(
                    hardMode ? Icons.lock_rounded : Icons.lock_open_rounded,
                    size: 15,
                    color: hardMode ? Colors.white : cs.primary,
                  ),
                  label: Text(
                    hardMode ? 'الوضع الصارم مفعّل (+25% XP)' : 'الوضع الصارم',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: hardMode ? Colors.white : cs.onSurface,
                    ),
                  ),
                  selectedColor: const Color(0xFFDC2626),
                  backgroundColor: Colors.white.withOpacity(0.9),
                  checkmarkColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                ),
              if (caps.supportsFlipToFocus && settings.flipToFocusEnabled)
                Chip(
                  avatar: const Icon(Icons.screen_rotation_rounded, size: 15),
                  label: const Text(
                    'اقلب الهاتف للتركيز ↻',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  backgroundColor: Colors.white.withOpacity(0.9),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
