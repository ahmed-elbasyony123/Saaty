import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../services/haptic_service.dart';

/// Today's period slots, the day's stat pills and the calendar preview.
class HomePeriodSlotsList extends StatelessWidget {
  final AppSettings settings;
  final List<int> displaySlots;
  final int currentSlot;
  final int interval;
  final bool outsideDayRange;
  final List<JournalEntry> todayLogs;
  final int focusMinutesToday;
  final int pomodorosToday;
  final List<CalendarEventItem> todayCalendarEvents;
  final void Function({int? hour, String? prefillText, String? prefillGoalId})
  onOpenCheckin;

  const HomePeriodSlotsList({
    super.key,
    required this.settings,
    required this.displaySlots,
    required this.currentSlot,
    required this.interval,
    required this.outsideDayRange,
    required this.todayLogs,
    required this.focusMinutesToday,
    required this.pomodorosToday,
    required this.todayCalendarEvents,
    required this.onOpenCheckin,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final todayKey = formatDateKey(now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 3) Today's periods list
        Text(
          'فترات اليوم',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...displaySlots.map((slot) {
          final slotSpan = (outsideDayRange && slot == currentSlot)
              ? 1
              : interval;
          final entries =
              todayLogs
                  .where((e) => e.hour >= slot && e.hour < slot + slotSpan)
                  .toList()
                ..sort((a, b) => a.hour.compareTo(b.hour));
          final isCurrent =
              now.hour >= slot &&
              now.hour < slot + slotSpan &&
              todayKey == formatDateKey(now);
          return Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isCurrent ? cs.primary : cs.outlineVariant,
                width: isCurrent ? 1.5 : 1,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                HapticService.tap();
                if (entries.isNotEmpty) {
                  onOpenCheckin(hour: entries.first.hour);
                } else {
                  onOpenCheckin(hour: slot);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      entries.isNotEmpty
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      color: entries.isNotEmpty ? cs.primary : cs.outline,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatSlotRangeArabic(slot, slotSpan),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          if (entries.isNotEmpty)
                            Text(
                              entries.map((e) => e.text).join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            )
                          else
                            Text(
                              'فترة فارغة',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (entries.isNotEmpty)
                      Text(
                        entries.first.mood ?? '',
                        style: const TextStyle(fontSize: 18),
                      )
                    else
                      Icon(Icons.add, size: 20, color: cs.primary),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _StatPill(label: 'تركيز اليوم', value: '${focusMinutesToday} د'),
            _StatPill(label: 'بومودورو', value: '${pomodorosToday}'),
            _StatPill(label: 'ساعات مسجّلة', value: '${todayLogs.length}'),
          ],
        ),
        if (todayCalendarEvents.isNotEmpty) ...[
          const SizedBox(height: 14),
          ...todayCalendarEvents
              .take(3)
              .map(
                (ev) => Card(
                  elevation: 0,
                  color: cs.secondaryContainer.withOpacity(0.4),
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.event, size: 18),
                    title: Text(
                      ev.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${formatHourArabic(ev.startHour)} - ${formatHourArabic(ev.endHour)}',
                    ),
                  ),
                ),
              ),
        ],
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;

  const _StatPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
