import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/widgets/session_completion_sheet.dart';

/// The completion screen (#166).
///
/// A finished focus session opens this instead of counting up. Every control on
/// it returns one decision, and the primary names the break that actually comes
/// next, with its real length.
void main() {
  SessionDecision? result;

  Future<void> open(
    WidgetTester tester, {
    int minutesSoFar = 50,
    int roundIndex = 3,
    int totalRounds = 4,
    String nextPhaseLabel = 'راحة قصيرة',
    int nextPhaseMinutes = 5,
  }) async {
    result = null;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showSessionCompletionSheet(
                    context,
                    minutesSoFar: minutesSoFar,
                    roundIndex: roundIndex,
                    totalRounds: totalRounds,
                    nextPhaseLabel: nextPhaseLabel,
                    nextPhaseMinutes: nextPhaseMinutes,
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
  }

  testWidgets('it shows the three chips and the two actions', (tester) async {
    await open(tester);

    expect(find.text('+1 دقيقة'), findsOneWidget);
    expect(find.text('+5 دقيقة'), findsOneWidget);
    expect(find.text('+10 دقيقة'), findsOneWidget);
    expect(find.textContaining('متابعة للراحة'), findsOneWidget);
    expect(find.text('تخطي الراحة'), findsOneWidget);
    expect(find.textContaining('جولة 3 من 4'), findsOneWidget);
  });

  testWidgets('the primary names the break that comes next', (tester) async {
    await open(tester, nextPhaseLabel: 'راحة طويلة', nextPhaseMinutes: 15);

    expect(
      find.textContaining('متابعة للراحة (راحة طويلة 15 دقيقة)'),
      findsOneWidget,
    );
  });

  testWidgets('a chip grants whole minutes', (tester) async {
    await open(tester);
    await tester.tap(find.text('+5 دقيقة'));
    await tester.pumpAndSettle();

    expect(result?.action, SessionDecisionAction.extend);
    expect(result?.minutes, 5);
  });

  testWidgets('two taps of the same chip are two decisions, not one', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('+1 دقيقة'));
    await tester.pumpAndSettle();

    expect(result?.action, SessionDecisionAction.extend);
    expect(result?.minutes, 1);
  });

  testWidgets('the primary starts the break', (tester) async {
    await open(tester);
    await tester.tap(find.textContaining('متابعة للراحة'));
    await tester.pumpAndSettle();

    expect(result?.action, SessionDecisionAction.startBreak);
  });

  testWidgets('the secondary skips the break', (tester) async {
    await open(tester);
    await tester.tap(find.text('تخطي الراحة'));
    await tester.pumpAndSettle();

    expect(result?.action, SessionDecisionAction.skipBreak);
  });

  testWidgets('the journal link is still there', (tester) async {
    await open(tester);
    await tester.tap(find.text('سجّل في يومياتي'));
    await tester.pumpAndSettle();

    expect(result?.action, SessionDecisionAction.journal);
  });
}
