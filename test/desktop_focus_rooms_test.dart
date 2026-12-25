import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/focus_rooms_screen.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_grid.dart';

import 'desktop_host.dart';

void main() {
  Widget screen() => FocusRoomsScreen(
    settings: AppSettings(),
    userName: 'أحمد',
    userAvatar: '🐣',
    onCompleteRoomSessionXp: (_) {},
  );

  testWidgets('the room list sits on the grid, controls beside the rooms',
      (tester) async {
    useDesktopWindow(tester);
    await tester.pumpWidget(desktopHost(screen()));
    await tester.pump();

    expect(find.byType(DesktopGridRow), findsOneWidget);
    expect(find.byType(DesktopCard), findsNWidgets(2));

    final row = tester.getRect(find.byType(DesktopGridRow));
    expect(
      row.width,
      lessThanOrEqualTo(SaatyMetrics.forWidth(1400).contentMaxWidth + 0.5),
    );
    // Four columns of controls, eight of open rooms.
    final cards = find.byType(DesktopCard);
    final left = tester.getRect(cards.first);
    final right = tester.getRect(cards.last);
    expect(left.width / (left.width + right.width), closeTo(4 / 12, 0.01));
    // One grid gutter between the two cells, whichever side RTL starts from.
    expect(
      left.width + right.width + SaatyMetrics.gridGutter,
      closeTo(row.width, 1),
    );
  });
}
