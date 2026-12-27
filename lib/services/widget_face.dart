import 'dart:math' as math;

/// The watch face the home widgets draw (#168, the "watch face" direction).
///
/// A `RemoteViews` layout cannot draw an arc, so the ring is a stepped
/// drawable the launcher draws itself and this file decides *which* step: the
/// day's progress in 48ths, plus the number in the middle. The geometry is
/// pure, so a test can check it without a canvas or a device.
class WatchFaceGeometry {
  const WatchFaceGeometry({
    required this.dayProgress,
    required this.hourAngles,
    required this.hoursToday,
  });

  /// How much of the day has passed, 0..1. The teal arc is this fraction of
  /// the ring, starting at midnight at the top and running clockwise.
  final double dayProgress;

  /// One angle per logged hour, in radians, measured clockwise from the top.
  final List<double> hourAngles;

  /// The number in the middle: how many hours are logged today.
  final int hoursToday;

  /// The arc's sweep, in radians.
  double get sweep => dayProgress * 2 * math.pi;
}

/// Builds the face from the day's logged hours and the clock.
///
/// [loggedHours] are the hours of the day (0-23) that already have an entry,
/// in any order and possibly with duplicates from two entries in one hour; the
/// face marks each hour once.
WatchFaceGeometry watchFaceGeometry({
  required Iterable<int> loggedHours,
  required DateTime now,
}) {
  final hours = <int>{
    for (final h in loggedHours)
      if (h >= 0 && h <= 23) h,
  }.toList()
    ..sort();
  final minutes = now.hour * 60 + now.minute;
  final progress = (minutes / (24 * 60)).clamp(0.0, 1.0);
  return WatchFaceGeometry(
    dayProgress: progress,
    hourAngles: <double>[
      for (final h in hours) _angleForFraction(h / 24),
    ],
    hoursToday: hours.length,
  );
}

/// Radians clockwise from the top of the ring for a 0..1 position.
double _angleForFraction(double fraction) =>
    fraction * 2 * math.pi - math.pi / 2;
