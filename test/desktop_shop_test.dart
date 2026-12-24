import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/shop_screen.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_grid.dart';

import 'desktop_host.dart';

void main() {
  Widget screen() => ShopScreen(
    availableXp: 1200,
    settings: AppSettings(),
    onUpdateSettings: (_) async {},
  );

  testWidgets('shop sections flow three to a grid row on the desktop',
      (tester) async {
    useDesktopWindow(tester);
    await tester.pumpWidget(desktopHost(screen()));
    await tester.pump();

    // The balance sits on the title line rather than in a band of its own.
    expect(find.text('متجر الـ XP'), findsOneWidget);
    expect(find.byType(DesktopGridFlow), findsWidgets);

    final flow = tester.getRect(find.byType(DesktopGridFlow).first);
    expect(
      flow.width,
      lessThanOrEqualTo(SaatyMetrics.forWidth(1400).contentMaxWidth + 0.5),
    );
    final expectedCell = (flow.width - SaatyMetrics.gridGutter * 2) / 3;
    final firstItem = tester.getRect(
      find.descendant(
        of: find.byType(DesktopGridFlow).first,
        matching: find.byType(Card),
      ).first,
    );
    expect(firstItem.width, closeTo(expectedCell, 1));
  });
}
