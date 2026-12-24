import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/screens/streaks/quests_section.dart';

/// Harness that behaves like the streaks screen: the claim flips the flag the
/// card reads, so a second tap is impossible once claimed.
class _Harness extends StatefulWidget {
  final void Function() onPersist;
  final void Function(int xp) onXp;

  const _Harness({required this.onPersist, required this.onXp});

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  bool claimed = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FriendQuestCard(
        settings: AppSettings(),
        totalLoggedHours: 40,
        friendQuestClaimed: claimed,
        onClaimFriendQuest: () async {
          setState(() => claimed = true);
          widget.onPersist();
        },
        onClaimChestXp: widget.onXp,
      ),
    );
  }
}

void main() {
  testWidgets('claiming the friend quest pays out once and hides the button', (
    tester,
  ) async {
    var persists = 0;
    var xp = 0;

    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: _Harness(onPersist: () => persists++, onXp: (v) => xp += v),
      ),
    );
    await tester.pump();

    final claim = find.textContaining('استلم مكافأة تحدي الأصدقاء');
    expect(claim, findsOneWidget);

    await tester.tap(claim);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(persists, 1);
    expect(xp, 150);
    expect(find.textContaining('استلم مكافأة تحدي الأصدقاء'), findsNothing);

    // Let the treasure-chest cutscene finish so no timer outlives the test.
    await tester.pump(const Duration(seconds: 5));
  });
}
