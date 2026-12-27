import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/focus_widget_state.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';

FocusWidgetSnapshot _snapshot({
  PomodoroPhase phase = PomodoroPhase.focus,
  bool running = false,
  int remainingSec = 0,
  int? endEpochMs,
  bool sessionInProgress = false,
  bool remoteOwner = false,
  bool remoteLeaseStale = false,
  int focusMinutes = 50,
}) =>
    buildFocusWidgetSnapshot(
      phase: phase,
      running: running,
      remainingSec: remainingSec,
      endEpochMs: endEpochMs,
      sessionInProgress: sessionInProgress,
      remoteOwner: remoteOwner,
      remoteLeaseStale: remoteLeaseStale,
      focusMinutes: focusMinutes,
    );

void main() {
  group('focus widget face (#168)', () {
    test('idle shows the next session and no countdown', () {
      final face = _snapshot();
      expect(face.state, FocusWidgetState.idle);
      expect(face.kicker, 'جلسة التركيز القادمة');
      expect(face.button, '▶ ابدأ ${countWithUnit(50, 'د')}');
      expect(face.showCountdown, isFalse);
      expect(face.endEpochMs, isNull);
    });

    test('a running focus phase carries the end time and a live countdown', () {
      final face = _snapshot(
        running: true,
        remainingSec: 1200,
        endEpochMs: 1700000000000,
        sessionInProgress: true,
      );
      expect(face.state, FocusWidgetState.running);
      expect(face.kicker, 'وقت التركيز');
      expect(face.showCountdown, isTrue);
      expect(face.endEpochMs, 1700000000000);
      expect(face.button, 'افتح ساعتي');
    });

    test('a break says so instead of claiming focus', () {
      final face = _snapshot(
        phase: PomodoroPhase.shortBreak,
        running: true,
        remainingSec: 300,
        endEpochMs: 1700000000000,
        sessionInProgress: true,
      );
      expect(face.kicker, 'استراحة');
      expect(face.phase, PomodoroPhase.shortBreak);
    });

    test('paused freezes the remaining time and keeps it on the face', () {
      final face = _snapshot(remainingSec: 745, sessionInProgress: true);
      expect(face.state, FocusWidgetState.paused);
      expect(face.kicker, 'متوقفة');
      expect(face.remainingSec, 745);
      expect(face.showCountdown, isTrue);
      expect(face.endEpochMs, isNull);
    });

    test('another device owning the session is labelled, never disguised', () {
      final face = _snapshot(
        running: true,
        remainingSec: 900,
        endEpochMs: 1700000000000,
        sessionInProgress: true,
        remoteOwner: true,
      );
      expect(face.state, FocusWidgetState.remote);
      expect(face.kicker, 'شغّالة على جهاز تاني');
      expect(face.showCountdown, isTrue);
    });

    test('a paused owner on another device is not called running', () {
      final face = _snapshot(
        remainingSec: 600,
        sessionInProgress: true,
        remoteOwner: true,
      );
      expect(face.state, FocusWidgetState.remote);
      expect(face.kicker, 'متوقفة على جهاز تاني');
      expect(face.showCountdown, isFalse);
    });

    test('a stale owner lease falls back to idle', () {
      final face = _snapshot(
        running: true,
        remainingSec: 900,
        endEpochMs: 1700000000000,
        sessionInProgress: true,
        remoteOwner: true,
        remoteLeaseStale: true,
      );
      expect(face.state, FocusWidgetState.idle);
      expect(face.showCountdown, isFalse);
    });

    test('a ticking session does not change the signature every second', () {
      final first = _snapshot(
        running: true,
        remainingSec: 1200,
        endEpochMs: 1700000000000,
        sessionInProgress: true,
      );
      final second = _snapshot(
        running: true,
        remainingSec: 1199,
        endEpochMs: 1700000000000,
        sessionInProgress: true,
      );
      expect(first.signature, second.signature);

      // Pausing is news even though the end time is gone.
      final paused = _snapshot(remainingSec: 1199, sessionInProgress: true);
      expect(paused.signature, isNot(first.signature));
    });

    test('a frozen value is part of the signature', () {
      final a = _snapshot(remainingSec: 745, sessionInProgress: true);
      final b = _snapshot(remainingSec: 744, sessionInProgress: true);
      expect(a.signature, isNot(b.signature));
    });
  });

  group('the widget preferences home_widget accepts', () {
    test('the end time crosses as a string, never a 64-bit int', () {
      // home_widget rejects a Dart int past 32 bits (it arrives as a Long and
      // the platform call errors), which would drop the whole push.
      final prefs = focusWidgetPrefs(
        _snapshot(
          running: true,
          remainingSec: 1200,
          endEpochMs: 1790000000000,
          sessionInProgress: true,
        ),
      );
      expect(prefs['saaty_focus_end_ms'], isA<String>());
      expect(prefs['saaty_focus_end_ms'], '1790000000000');
    });

    test('every value is a type the plugin writes', () {
      final prefs = focusWidgetPrefs(
        _snapshot(remainingSec: 745, sessionInProgress: true),
      );
      for (final value in prefs.values) {
        expect(value, isA<Object>());
        expect(
          value is String || value is int || value is bool || value is double,
          isTrue,
          reason: '$value has a type home_widget cannot save',
        );
        if (value is int) {
          expect(value, lessThan(1 << 31));
        }
      }
    });

    test('idle writes a zero end time rather than nothing', () {
      final prefs = focusWidgetPrefs(_snapshot());
      expect(prefs['saaty_focus_end_ms'], '0');
      expect(prefs['saaty_focus_show_countdown'], 0);
      expect(prefs['saaty_focus_state'], 'idle');
    });
  });
}
