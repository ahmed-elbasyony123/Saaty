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
