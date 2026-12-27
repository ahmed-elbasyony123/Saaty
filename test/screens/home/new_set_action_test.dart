import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/screens/home/focus_session_chrome.dart';
import 'package:saaty_journal/widgets/new_set_sheet.dart';

/// Starting a fresh set from the round indicator (#171).
void main() {
  group('the round indicator', () {
    Widget host({VoidCallback? onStartNewSet, int done = 2, int total = 4}) {
      return MaterialApp(
        home: Scaffold(
          body: Center(
            child: FocusRoundsIndicator(
              focusDoneInCycle: done,
              totalRounds: total,
              activeColor: Colors.teal,
              inactiveColor: Colors.grey,
              labelColor: Colors.black54,
              onStartNewSet: onStartNewSet,
            ),
          ),
        ),
      );
    }

    testWidgets('shows the round it is on', (tester) async {
      await tester.pumpWidget(host());

      expect(find.text('جولة 3 من 4'), findsOneWidget);
    });

    testWidgets('is a button when it can start a new set', (tester) async {
      var taps = 0;
      await tester.pumpWidget(host(onStartNewSet: () => taps++));

      expect(find.byTooltip('ابدأ مجموعة جديدة'), findsOneWidget);
      await tester.tap(find.text('جولة 3 من 4'));
      await tester.pump();

      expect(taps, 1);
    });

    testWidgets('is plain text when it cannot', (tester) async {
      await tester.pumpWidget(host());

      expect(find.byTooltip('ابدأ مجموعة جديدة'), findsNothing);
      expect(find.byType(InkWell), findsNothing);
    });
  });

  group('the new-set sheet', () {
    Future<bool?> open(WidgetTester tester, {required bool running}) async {
      bool? answer;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    answer = await showNewSetSheet(
                      context,
                      roundIndex: 3,
                      totalRounds: 4,
                      sessionRunning: running,
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return answer;
    }

    testWidgets('says the running session is not cancelled', (tester) async {
      await open(tester, running: true);

      expect(find.textContaining('الجلسة الحالية مكمّلة'), findsOneWidget);
      expect(find.text('ابدأ مجموعة جديدة'), findsOneWidget);
    });

    testWidgets('confirms and returns true', (tester) async {
      await open(tester, running: true);
      await tester.tap(find.text('ابدأ مجموعة جديدة'));
      await tester.pumpAndSettle();

      expect(find.text('ابدأ مجموعة جديدة'), findsNothing);
    });

    testWidgets('can be dismissed without starting anything', (tester) async {
      await open(tester, running: false);
      await tester.tap(find.textContaining('سيبها زي ما هي'));
      await tester.pumpAndSettle();

      expect(find.text('مجموعة جديدة'), findsNothing);
    });
  });

  test('the three focus views use the shared indicator', () {
    const views = [
      'lib/screens/home/home_cinema_view.dart',
      'lib/screens/home/home_flip_clock_view.dart',
      'lib/screens/home/home_horizon_view.dart',
    ];
    for (final path in views) {
      final source = File(path).readAsStringSync();
      expect(
        source.contains('FocusRoundsIndicator'),
        isTrue,
        reason: '$path must use the shared round indicator (#171)',
      );
      expect(
        source.contains('جولة '),
        isFalse,
        reason: '$path must not build its own round label (#171)',
      );
    }
  });
}
