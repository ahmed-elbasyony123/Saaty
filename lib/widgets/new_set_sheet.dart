import 'package:flutter/material.dart';

import '../services/haptic_service.dart';
import 'adaptive_modal.dart';

/// The action behind the round indicator (#171).
///
/// Tapping the round label opens this, and this is where a new set starts. The
/// copy has to say what does *not* happen, because the likeliest misreading is
/// that a new set cancels the session that is running. It does not.
Future<bool?> showNewSetSheet(
  BuildContext context, {
  required int roundIndex,
  required int totalRounds,
  required bool sessionRunning,
}) {
  return showAdaptiveModal<bool>(
    context: context,
    desktopMaxWidth: SaatyDialogWidth.goalPicker,
    builder: (sheetContext) => _NewSetBody(
      roundIndex: roundIndex,
      totalRounds: totalRounds,
      sessionRunning: sessionRunning,
    ),
  );
}

class _NewSetBody extends StatelessWidget {
  const _NewSetBody({
    required this.roundIndex,
    required this.totalRounds,
    required this.sessionRunning,
  });

  final int roundIndex;
  final int totalRounds;
  final bool sessionRunning;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'مجموعة جديدة',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              sessionRunning
                  ? 'هيبدأ العد من جولة 1 من $totalRounds، والجلسة الحالية مكمّلة زي ما هي وبتتسجل عادي.'
                  : 'هيبدأ العد من جولة 1 من $totalRounds. الجلسات اللي اتسجلت قبل كده مابتتأثرش.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                HapticService.tap();
                Navigator.of(context).pop(true);
              },
              child: const Text('ابدأ مجموعة جديدة'),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () {
                HapticService.tap();
                Navigator.of(context).pop(false);
              },
              child: Text(
                'سيبها زي ما هي (جولة $roundIndex من $totalRounds)',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
