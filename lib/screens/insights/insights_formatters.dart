/// Formats a minute count the way the insights cards show durations.
String formatMinutesAsDuration(int totalMinutes) {
  if (totalMinutes < 60) return '$totalMinutes د';
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  return m == 0 ? '$h س' : '$h س $m د';
}
