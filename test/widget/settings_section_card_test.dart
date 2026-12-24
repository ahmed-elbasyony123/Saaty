import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/widgets/settings_section_card.dart';

void main() {
  Future<void> pumpCard(WidgetTester tester, {String title = 'الخصوصية'}) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsSectionCard(
            title: title,
            icon: Icons.lock_outline_rounded,
            child: Column(
              children: const [
                Text('section-child-a'),
                Text('section-child-b'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows the section title, icon and every child',
      (tester) async {
    await pumpCard(tester);

    expect(find.text('الخصوصية'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(find.text('section-child-a'), findsOneWidget);
    expect(find.text('section-child-b'), findsOneWidget);
  });

  testWidgets('renders the card surface with the theme outline',
      (tester) async {
    await pumpCard(tester);

    final container = tester.widget<Container>(
      find.descendant(
        of: find.byType(SettingsSectionCard),
        matching: find.byType(Container),
      ).first,
    );
    final decoration = container.decoration! as BoxDecoration;
    final scheme =
        Theme.of(tester.element(find.byType(SettingsSectionCard))).colorScheme;

    expect(decoration.color, scheme.surface);
    expect(decoration.borderRadius, BorderRadius.circular(20));
    expect((decoration.border! as Border).top.color, scheme.outlineVariant);
  });
}
