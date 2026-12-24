import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/screens/home/home_oled_aod_view.dart';

void main() {
  Future<void> pumpView(WidgetTester tester, {VoidCallback? onExit}) {
    return tester.pumpWidget(
      MaterialApp(
        home: HomeOledAodView(
          remainingSec: 12 * 60 + 34,
          phase: PomodoroPhase.focus,
          effectiveHardMode: false,
          taskText: 'ship the prefactor',
          onExit: onExit ?? () {},
        ),
      ),
    );
  }

  testWidgets('shows the remaining time and the task', (tester) async {
    await pumpView(tester);

    expect(find.text('12:34'), findsOneWidget);
    expect(find.text('ship the prefactor'), findsOneWidget);
  });
}
