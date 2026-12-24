import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/insights_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Characterization seam over `InsightsScreen`: the behaviour the split into
/// screen-private cards must keep.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<PomodoroSession> deleted;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.android(),
    );
    deleted = [];
  });

  tearDown(AppDependencies.resetForTest);

  String today() => formatDateKey(DateTime.now());

  List<JournalEntry> entries() => [
    JournalEntry(
      id: 'e1',
      date: today(),
      hour: 9,
      text: 'deep work',
      category: 'عمل',
      mood: '😊',
    ),
  ];

  List<PomodoroSession> sessions() => [
    PomodoroSession(
      id: 'p1',
      date: today(),
      startedAt: DateTime.now()
          .subtract(const Duration(hours: 2))
          .millisecondsSinceEpoch,
      durationMinutes: 25,
    ),
  ];

  Future<void> pumpInsights(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InsightsScreen(
            entries: entries(),
            goals: const [],
            healthLogs: const [],
            pomodoroSessions: sessions(),
            onDeletePomodoroSession: (session) async => deleted.add(session),
            settings: AppSettings(),
            onFocusStaleGoal: (_) {},
            onApplyAdaptivePomodoro: (_, __) {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('renders the insights cards', (tester) async {
    await pumpInsights(tester);

    expect(find.text('🍅 سجل جلسات البومودورو'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
