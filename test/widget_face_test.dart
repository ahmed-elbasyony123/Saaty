import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/widget_face.dart';

void main() {
  group('watch face geometry (#168)', () {
    test('the arc is the fraction of the day that has passed', () {
      expect(
        watchFaceGeometry(loggedHours: const [], now: DateTime(2026, 12, 27, 0))
            .dayProgress,
        0,
      );
      expect(
        watchFaceGeometry(loggedHours: const [], now: DateTime(2026, 12, 27, 12))
            .dayProgress,
        closeTo(0.5, 1e-9),
      );
      final late = watchFaceGeometry(
        loggedHours: const [],
        now: DateTime(2026, 12, 27, 18, 0),
      );
      expect(late.dayProgress, closeTo(0.75, 1e-9));
      expect(late.sweep, closeTo(0.75 * 2 * math.pi, 1e-9));
    });

    test('midnight sits at the top and noon at the bottom', () {
      final face = watchFaceGeometry(
        loggedHours: const [0, 6, 12, 18],
        now: DateTime(2026, 12, 27, 9),
      );
      expect(face.hourAngles[0], closeTo(-math.pi / 2, 1e-9)); // 00:00 top
      expect(face.hourAngles[1], closeTo(0, 1e-9)); // 06:00 right
      expect(face.hourAngles[2], closeTo(math.pi / 2, 1e-9)); // 12:00 bottom
      expect(face.hourAngles[3].abs(), closeTo(math.pi, 1e-9)); // 18:00 left
    });

    test('the middle number counts the hours logged today, once each', () {
      final face = watchFaceGeometry(
        loggedHours: const [9, 9, 14, 20],
        now: DateTime(2026, 12, 27, 21),
      );
      expect(face.hoursToday, 3);
      expect(face.hourAngles.length, 3);
    });

    test('an hour outside the day is not drawn', () {
      final face = watchFaceGeometry(
        loggedHours: const [-1, 24, 7],
        now: DateTime(2026, 12, 27, 21),
      );
      expect(face.hoursToday, 1);
    });

    test('an empty day still has a face', () {
      final face = watchFaceGeometry(
        loggedHours: const [],
        now: DateTime(2026, 12, 27, 8, 30),
      );
      expect(face.hoursToday, 0);
      expect(face.hourAngles, isEmpty);
      expect(face.dayProgress, greaterThan(0));
    });
  });

  group('painting', () {
    test('paints a PNG the provider can decode', () async {
      final face = watchFaceGeometry(
        loggedHours: const [8, 13, 19],
        now: DateTime(2026, 12, 27, 20, 15),
      );
      final png = await paintWatchFace(face: face, size: 128);
      expect(png, isNotNull);
      // PNG signature.
      expect(png!.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);

      final encoded = encodeWatchFace(png);
      expect(base64Decode(encoded), png);
      expect(encoded, isA<String>());
    });

    test('a zero size is refused rather than throwing', () async {
      final face = watchFaceGeometry(
        loggedHours: const [],
        now: DateTime(2026, 12, 27),
      );
      expect(await paintWatchFace(face: face, size: 0), isNull);
    });
  });
}
