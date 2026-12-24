import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/widgets/clock_pill.dart';

void main() {
  Future<void> pumpPill(
    WidgetTester tester, {
    DateTime? time,
    int? batteryPercent,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClockPill(
            time: time ?? DateTime(2026, 12, 24, 7, 5),
            batteryPercent: batteryPercent,
          ),
        ),
      ),
    );
  }

  testWidgets('shows the zero-padded time and nothing else without a battery', (
    tester,
  ) async {
    await pumpPill(tester);

    expect(find.text('07:05'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.byIcon(Icons.battery_full_rounded), findsNothing);
  });

  testWidgets('shows a healthy battery reading', (tester) async {
    await pumpPill(tester, batteryPercent: 80);

    expect(find.text('80%'), findsOneWidget);
    expect(find.byIcon(Icons.battery_full_rounded), findsOneWidget);
  });

  testWidgets('flags a low battery', (tester) async {
    await pumpPill(tester, batteryPercent: 12);

    expect(find.text('12%'), findsOneWidget);
    expect(find.byIcon(Icons.battery_alert_rounded), findsOneWidget);
  });
}
