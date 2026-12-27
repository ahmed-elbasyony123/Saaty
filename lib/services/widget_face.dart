import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// The watch face the home widgets draw (#168, the "watch face" direction).
///
/// A `RemoteViews` layout cannot draw a dynamic arc, so the face is painted
/// once in Dart and handed over as a PNG. Everything a test can check — where
/// the arc ends, where the hour dots sit, what the middle number counts — is
/// computed here without touching a canvas; [paintWatchFace] only draws it.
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

/// Draws the ring and returns PNG bytes for `RemoteViews.setImageViewBitmap`.
///
/// [size] is the square pixel size; the provider asks for roughly the widget's
/// dp size so the bitmap never has to be scaled up on the home screen.
Future<Uint8List?> paintWatchFace({
  required WatchFaceGeometry face,
  required int size,
  int ringColor = 0xFF2DD4BF,
  int trackColor = 0xFF1E3A45,
  int dotColor = 0xFFFFC800,
}) async {
  if (size <= 0) return null;
  final side = size.toDouble();
  final center = ui.Offset(side / 2, side / 2);
  final stroke = side * 0.045;
  final radius = side / 2 - stroke * 1.6;

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);

  // The track the day runs on.
  canvas.drawCircle(
    center,
    radius,
    ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = ui.Color(trackColor),
  );

  // The day's progress.
  if (face.sweep > 0) {
    canvas.drawArc(
      ui.Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      face.sweep,
      false,
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = ui.StrokeCap.round
        ..color = ui.Color(ringColor),
    );
  }

  // Hour ticks, drawn after the arc so they read on the teal band the way
  // they do on the reference: short dark marks, longer on the quarters.
  final tickPaint = ui.Paint()
    ..strokeWidth = side * 0.007
    ..strokeCap = ui.StrokeCap.round
    ..color = const ui.Color(0xFF06231F).withValues(alpha: 0.45);
  for (var h = 0; h < 24; h++) {
    final a = _angleForFraction(h / 24);
    final inner = radius - stroke * 0.42;
    final outer = radius + stroke * 0.42;
    canvas.drawLine(
      center + ui.Offset(math.cos(a) * inner, math.sin(a) * inner),
      center + ui.Offset(math.cos(a) * outer, math.sin(a) * outer),
      tickPaint,
    );
  }

  // The hours already logged.
  final dotPaint = ui.Paint()..color = ui.Color(dotColor);
  final dotRadius = side * 0.026;
  for (final angle in face.hourAngles) {
    canvas.drawCircle(
      center + ui.Offset(math.cos(angle) * radius, math.sin(angle) * radius),
      dotRadius,
      dotPaint,
    );
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (data == null) {
    // Not an exception, and easy to miss: the picture rasterised but the PNG
    // encode gave nothing back. Saying so is the difference between "the face
    // is missing" and knowing why.
    throw StateError('paintWatchFace: PNG encode returned no bytes');
  }
  return data.buffer.asUint8List();
}

/// Base64 for the widget's shared preferences, where only strings survive.
String encodeWatchFace(Uint8List png) => base64Encode(png);
