import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/insights/pomodoro_history_card.dart';

void main() {
  late List<PomodoroSession> deleted;

  final session = PomodoroSession(
    id: 'p1',
    date: '2026-12-24',
    startedAt: DateTime(2026, 12, 24, 9).millisecondsSinceEpoch,
    durationMinutes: 25,
  );

  Future<void> pumpCard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PomodoroHistoryCard(
            goals: const [],
            sessions: [session],
            onDeletePomodoroSession: (s) async => deleted.add(s),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  setUp(() => deleted = []);

  Future<void> pumpRows(WidgetTester tester, List<PomodoroSession> rows) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PomodoroHistoryCard(
            goals: const [],
            sessions: rows,
            onDeletePomodoroSession: (s) async => deleted.add(s),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('a cancelled or abandoned row says so instead of «يدوية»',
      (tester) async {
    // Cancelled and abandoned rows are `isManual` too, so the badge has to
    // read the reason first: calling one «يدوية» would say the user logged it
    // by hand, which is the opposite of what happened (#92).
    await pumpRows(tester, [
      PomodoroSession(
        id: 'p_done',
        date: '2026-12-24',
        startedAt: DateTime(2026, 12, 24, 9).millisecondsSinceEpoch,
        durationMinutes: 25,
        endedReason: PomodoroSession.reasonCompleted,
        xpEarned: 40,
        telemetrySource: PomodoroSession.sourceLive,
      ),
      PomodoroSession(
        id: 'p_cancel',
        date: '2026-12-24',
        startedAt: DateTime(2026, 12, 24, 10).millisecondsSinceEpoch,
        durationMinutes: 2,
        isManual: true,
        endedReason: PomodoroSession.reasonCancelled,
        telemetrySource: PomodoroSession.sourceLive,
      ),
      PomodoroSession(
        id: 'p_abandon',
        date: '2026-12-24',
        startedAt: DateTime(2026, 12, 24, 11).millisecondsSinceEpoch,
        durationMinutes: 5,
        isManual: true,
        endedReason: PomodoroSession.reasonAbandoned,
        telemetrySource: PomodoroSession.sourceLive,
      ),
      PomodoroSession(
        id: 'p_manual',
        date: '2026-12-24',
        startedAt: DateTime(2026, 12, 24, 12).millisecondsSinceEpoch,
        durationMinutes: 30,
        isManual: true,
        endedReason: PomodoroSession.reasonManual,
        telemetrySource: PomodoroSession.sourceManual,
      ),
    ]);

    expect(find.text('ملغية • 0 XP'), findsOneWidget);
    expect(find.text('متقطعة • 0 XP'), findsOneWidget);
    expect(find.text('يدوية • 0 XP'), findsOneWidget);
    expect(find.text('+40 XP'), findsOneWidget);
  });

  testWidgets('the KPI counts only rows that are sessions', (tester) async {
    await pumpRows(tester, [
      PomodoroSession(
        id: 'p_done',
        date: '2026-12-24',
        startedAt: DateTime(2026, 12, 24, 9).millisecondsSinceEpoch,
        durationMinutes: 25,
        endedReason: PomodoroSession.reasonCompleted,
        telemetrySource: PomodoroSession.sourceLive,
      ),
      PomodoroSession(
        id: 'p_cancel',
        date: '2026-12-24',
        startedAt: DateTime(2026, 12, 24, 10).millisecondsSinceEpoch,
        durationMinutes: 10,
        isManual: true,
        endedReason: PomodoroSession.reasonCancelled,
        telemetrySource: PomodoroSession.sourceLive,
      ),
    ]);

    // One session of 25 minutes, not two of 35.
    expect(find.textContaining('1 جلسة'), findsOneWidget);
  });

  testWidgets('shows the session count and duration', (tester) async {
    await pumpCard(tester);

    expect(find.text('🍅 سجل جلسات البومودورو'), findsOneWidget);
    expect(find.textContaining('25 د'), findsWidgets);
  });

  testWidgets('deleting a session reports it to the caller', (tester) async {
    await pumpCard(tester);

    await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(deleted, hasLength(1));
    expect(deleted.single.id, 'p1');
  });
}
