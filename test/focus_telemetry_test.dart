import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/focus_telemetry.dart';

/// The recorder behind a session's telemetry (#92).
///
/// Every test here is about the difference between "measured zero" and "not
/// measured", which is the rule the dataset rests on.
void main() {
  var nowMs = DateTime(2026, 12, 25, 9, 0).millisecondsSinceEpoch;
  late FocusTelemetryRecorder recorder;

  setUp(() {
    nowMs = DateTime(2026, 12, 25, 9, 0).millisecondsSinceEpoch;
    recorder = FocusTelemetryRecorder(
      clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
    );
  });

  void advance(int seconds) => nowMs += seconds * 1000;

  test('a clean session measures zero pauses and no first-pause time', () {
    recorder.begin();
    advance(1500);

    final signals = recorder.freeze(endedAtMs: nowMs)!;
    expect(signals.pauseCount, 0);
    expect(signals.totalPauseSec, 0);
    // No pause is not a pause at zero seconds.
    expect(signals.timeToFirstPauseSec, isNull);
    expect(signals.longestFocusSec, 1500);
    expect(signals.awayCount, 0);
    expect(signals.awaySec, 0);
    expect(signals.unfocusedSec, 0);
  });

  test('two pauses are counted, timed, and break the longest run', () {
    recorder.begin();
    advance(300); // five minutes of focus
    recorder.pause();
    advance(60); // one minute paused
    recorder.resume();
    advance(120); // two minutes of focus
    recorder.pause();
    advance(30);
    recorder.resume();
    advance(60);
    final signals = recorder.freeze(endedAtMs: nowMs)!;

    expect(signals.pauseCount, 2);
    expect(signals.totalPauseSec, 90);
    expect(signals.timeToFirstPauseSec, 300);
    // 300 s, then 120 s, then 60 s: the first stretch is the longest.
    expect(signals.longestFocusSec, 300);
  });

  test('a pause that outlives the session is capped at its end', () {
    recorder.begin();
    advance(600);
    recorder.pause();
    // The session ends ten minutes into the pause, not an hour later.
    final endedAt = nowMs + 10 * 60 * 1000;
    final signals = recorder.freeze(endedAtMs: endedAt)!;

    expect(signals.pauseCount, 1);
    expect(signals.totalPauseSec, 600);
    expect(signals.longestFocusSec, 600);
  });

  test('away time is counted and capped the same way', () {
    recorder.begin();
    advance(100);
    recorder.awayStart();
    advance(50);
    recorder.awayEnd();
    advance(100);
    recorder.awayStart();
    // Still away when the session ends.
    final endedAt = nowMs + 20 * 1000;
    final signals = recorder.freeze(endedAtMs: endedAt)!;

    expect(signals.awayCount, 2);
    expect(signals.awaySec, 70);
  });

  test('a second away start without an end is one absence, not two', () {
    recorder.begin();
    recorder.awayStart();
    advance(10);
    recorder.awayStart();
    advance(10);
    recorder.awayEnd();
    final signals = recorder.freeze(endedAtMs: nowMs)!;
    expect(signals.awayCount, 1);
    expect(signals.awaySec, 20);
  });

  test('unfocused time is its own column', () {
    recorder.begin();
    advance(60);
    recorder.unfocusedStart();
    advance(45);
    recorder.unfocusedEnd();
    final signals = recorder.freeze(endedAtMs: nowMs)!;

    expect(signals.unfocusedSec, 45);
    // Losing focus is not absence.
    expect(signals.awaySec, 0);
  });

  test('a clock that moves backwards does not throw and adds no time', () {
    recorder.begin();
    advance(600);
    recorder.pause();
    recorder.awayStart();
    recorder.unfocusedStart();
    // The device clock is corrected backwards while all three stretches are
    // open. `clamp(0, negative)` throws in Dart, so this used to be a crash in
    // the middle of writing a session.
    nowMs -= 300 * 1000;

    final signals = recorder.freeze(endedAtMs: nowMs)!;
    expect(signals.pauseCount, 1);
    expect(signals.totalPauseSec, 0);
    expect(signals.awayCount, 1);
    expect(signals.awaySec, 0);
    expect(signals.unfocusedSec, 0);
    // The first pause did happen, and its time was measured before the clock
    // moved.
    expect(signals.timeToFirstPauseSec, 600);
  });

  test('a backwards clock between pause and resume adds no paused time', () {
    recorder.begin();
    advance(300);
    recorder.pause();
    nowMs -= 60 * 1000;
    recorder.resume();
    advance(60);

    final signals = recorder.freeze(endedAtMs: nowMs)!;
    expect(signals.totalPauseSec, 0);
    expect(signals.pauseCount, 1);
  });

  test('nothing measured returns null rather than zeros', () {
    // A session that never began has nothing to report, which is how a
    // hand-logged row ends up with nulls.
    expect(recorder.freeze(endedAtMs: nowMs), isNull);
  });

  test('beginning a second session clears the first one', () {
    recorder.begin();
    advance(100);
    recorder.pause();
    advance(100);
    recorder.resume();
    advance(100);
    recorder.freeze(endedAtMs: nowMs);

    advance(10);
    recorder.begin();
    advance(60);
    final signals = recorder.freeze(endedAtMs: nowMs)!;
    expect(signals.pauseCount, 0);
    expect(signals.timeToFirstPauseSec, isNull);
    expect(signals.longestFocusSec, 60);
  });

  test('toJson/restoreFromJson preserves running and paused measurements', () {
    recorder.begin(platform: 'android');
    advance(120);
    recorder.awayStart();
    advance(30);
    recorder.awayEnd();
    advance(150); // 300s uninterrupted focus
    recorder.pause();
    advance(45);

    final serialized = recorder.toJson();
    expect(serialized, isNotEmpty);

    final restored = FocusTelemetryRecorder(
      clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
    );
    restored.restoreFromJson(serialized);
    restored.resume();
    advance(90);
    final signals = restored.freeze(endedAtMs: nowMs)!;

    expect(signals.pauseCount, 1);
    expect(signals.totalPauseSec, 45);
    expect(signals.timeToFirstPauseSec, 300);
    expect(signals.longestFocusSec, 300);
    expect(signals.awayCount, 1);
    expect(signals.awaySec, 30);
    expect(signals.measuredAway, isTrue);
    expect(signals.measuredUnfocused, isFalse);
  });

  test('transferOut closes open stretches without counting a pause', () {
    recorder.begin(platform: 'android');
    advance(200);
    recorder.awayStart();
    advance(25);
    recorder.transferOut(atMs: nowMs);
    advance(200); // focus continues uninterrupted on the new device

    final signals = recorder.freeze(endedAtMs: nowMs)!;
    expect(signals.pauseCount, 0);
    expect(signals.totalPauseSec, 0);
    expect(signals.timeToFirstPauseSec, isNull);
    expect(signals.longestFocusSec, 425);
    expect(signals.awayCount, 1);
    expect(signals.awaySec, 25);
    expect(signals.measuredAway, isTrue);
  });

  test('Android to Windows hand-off retains both away and unfocused signals', () {
    recorder.begin(platform: 'android');
    advance(100);
    recorder.awayStart();
    advance(40);
    recorder.awayEnd();
    advance(60);
    recorder.transferOut(atMs: nowMs);

    final wire = recorder.toJson();
    final laptopRecorder = FocusTelemetryRecorder(
      clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
    );
    laptopRecorder.restoreFromJson(wire);
    laptopRecorder.recordPlatform('windows');
    advance(100);
    laptopRecorder.unfocusedStart();
    advance(55);
    laptopRecorder.unfocusedEnd();
    advance(45);

    final signals = laptopRecorder.freeze(endedAtMs: nowMs)!;
    expect(signals.pauseCount, 0);
    expect(signals.totalPauseSec, 0);
    expect(signals.longestFocusSec, 400);
    expect(signals.awayCount, 1);
    expect(signals.awaySec, 40);
    expect(signals.unfocusedSec, 55);
    expect(signals.measuredAway, isTrue);
    expect(signals.measuredUnfocused, isTrue);
  });
}
