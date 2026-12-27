import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/screens/home/session_end_action.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';

/// The end control's rule (#169).
///
/// The full-screen timer used to show a control labelled "إنهاء الجلسة" wired to
/// the cancel path, so the obvious way out of a session threw it away. One rule
/// now decides both the action and the label, for every surface.
void main() {
  group('end control rule', () {
    test('a focus session with overtime on ends and banks', () {
      expect(
        sessionEndActionFor(
          phase: PomodoroPhase.focus,
          overtimeEnabled: true,
        ),
        SessionEndAction.endSession,
      );
      expect(
        sessionEndLabelFor(
          phase: PomodoroPhase.focus,
          overtimeEnabled: true,
        ),
        'إنهاء الجلسة',
      );
    });

    test('a focus session with overtime off discards, and says so', () {
      expect(
        sessionEndActionFor(
          phase: PomodoroPhase.focus,
          overtimeEnabled: false,
        ),
        SessionEndAction.discardSession,
      );
      expect(
        sessionEndLabelFor(
          phase: PomodoroPhase.focus,
          overtimeEnabled: false,
        ),
        'إلغاء الجلسة',
      );
    });

    test('a break is skipped, in either overtime setting', () {
      for (final overtime in [true, false]) {
        expect(
          sessionEndActionFor(
            phase: PomodoroPhase.shortBreak,
            overtimeEnabled: overtime,
          ),
          SessionEndAction.skipBreak,
        );
        expect(
          sessionEndActionFor(
            phase: PomodoroPhase.longBreak,
            overtimeEnabled: overtime,
          ),
          SessionEndAction.skipBreak,
        );
        expect(
          sessionEndLabelFor(
            phase: PomodoroPhase.shortBreak,
            overtimeEnabled: overtime,
          ),
          'تخطّي الراحة',
        );
      }
    });

    test('no control labelled إنهاء الجلسة can discard a session', () {
      for (final phase in PomodoroPhase.values) {
        for (final overtime in [true, false]) {
          final action =
              sessionEndActionFor(phase: phase, overtimeEnabled: overtime);
          final label =
              sessionEndLabelFor(phase: phase, overtimeEnabled: overtime);
          if (label == 'إنهاء الجلسة') {
            expect(
              action,
              SessionEndAction.endSession,
              reason: 'a control that promises to end must not discard',
            );
          }
        }
      }
    });
  });

  test('the full-screen views take their label from the screen', () {
    const views = [
      'lib/screens/home/home_cinema_view.dart',
      'lib/screens/home/home_flip_clock_view.dart',
      'lib/screens/home/home_horizon_view.dart',
    ];
    for (final path in views) {
      final source = File(path).readAsStringSync();
      expect(
        source.contains('endLabel'),
        isTrue,
        reason: '$path must take its end label from the screen (#169)',
      );
      expect(
        source.contains("'إنهاء الجلسة'"),
        isFalse,
        reason: '$path must not hardcode the end label; it is resolved once '
            'in home_screen.dart (#169)',
      );
    }
  });

  test('the card and the views resolve the label the same way', () {
    final home = File('lib/screens/home_screen.dart').readAsStringSync();
    expect(
      'sessionEndLabelFor'.allMatches(home).length,
      greaterThanOrEqualTo(2),
      reason: 'both the desktop card and the full-screen timer must ask the '
          'shared rule for their label (#169)',
    );
    expect(
      'sessionEndActionFor'.allMatches(home).length,
      greaterThanOrEqualTo(1),
      reason: 'the end action must come from the shared rule (#169)',
    );
  });
}
