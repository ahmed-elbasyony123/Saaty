import '../../models/app_models.dart';

/// Hours covered by calendar events, used to keep reminders out of meetings.
Set<int> computeBusyHours(List<CalendarEventItem> events) {
  final set = <int>{};
  for (final ev in events) {
    for (int h = ev.startHour; h < ev.endHour; h++) {
      set.add(h);
    }
  }
  return set;
}
