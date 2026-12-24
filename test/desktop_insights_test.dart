import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/insights_screen.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';

/// The stats screen on the desktop grid.
void main() {
  Widget host({bool desktop = true}) {
    final screen = InsightsScreen(
      entries: const <JournalEntry>[],
      goals: const <Goal>[],
      pomodoroSessions: const <PomodoroSession>[],
      healthLogs: const <HealthLog>[],
      settings: AppSettings(),
      onFocusStaleGoal: (_) {},
      onApplyAdaptivePomodoro: (_, __) {},
    );
    return MaterialApp(
      theme: buildDesktopTheme(brightness: Brightness.dark),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: desktop
            ? SaatyPaletteScope(
                palette: SaatyPalette.dark,
                metrics: SaatyMetrics.forWidth(1400),
                child: Scaffold(body: screen),
              )
            : Scaffold(body: screen),
      ),
    );
  }

  testWidgets('in the shell it lays the cards out on the grid',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host());
    await tester.pump();

    // The range control sits beside the title rather than under it.
    expect(find.text('تحليلات الإنتاجية والطاقة'), findsOneWidget);
    expect(find.byType(SegmentedButton<int>), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
  });

  testWidgets('outside the shell it keeps the scrolling list', (tester) async {
    await tester.pumpWidget(host(desktop: false));
    await tester.pump();
    expect(find.byType(ListView), findsOneWidget);
  });
}
