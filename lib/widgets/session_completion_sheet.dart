import 'package:flutter/material.dart';

import '../services/haptic_service.dart';
import 'adaptive_modal.dart';

/// What the user chose on the completion screen (#166).
class SessionDecision {
  const SessionDecision.extend(this.minutes)
      : action = SessionDecisionAction.extend;
  const SessionDecision.startBreak()
      : action = SessionDecisionAction.startBreak,
        minutes = 0;
  const SessionDecision.skipBreak()
      : action = SessionDecisionAction.skipBreak,
        minutes = 0;
  const SessionDecision.journal()
      : action = SessionDecisionAction.journal,
        minutes = 0;

  final SessionDecisionAction action;
  final int minutes;
}

enum SessionDecisionAction { extend, startBreak, skipBreak, journal }

/// The screen a finished focus session opens instead of counting up (#166).
///
/// Extra time is explicit here: whole minutes, chosen by the user, in blocks.
/// Nothing runs on its own, so there is no unattended overtime to lose, and the
/// session is recorded once, when the user leaves this screen.
Future<SessionDecision?> showSessionCompletionSheet(
  BuildContext context, {
  required int minutesSoFar,
  required int roundIndex,
  required int totalRounds,
  required String nextPhaseLabel,
  required int nextPhaseMinutes,
}) {
  return showAdaptiveModal<SessionDecision>(
    context: context,
    barrierDismissible: false,
    desktopMaxWidth: SaatyDialogWidth.checkin,
    builder: (sheetContext) => _SessionCompletionBody(
      minutesSoFar: minutesSoFar,
      roundIndex: roundIndex,
      totalRounds: totalRounds,
      nextPhaseLabel: nextPhaseLabel,
      nextPhaseMinutes: nextPhaseMinutes,
    ),
  );
}

class _SessionCompletionBody extends StatelessWidget {
  const _SessionCompletionBody({
    required this.minutesSoFar,
    required this.roundIndex,
    required this.totalRounds,
    required this.nextPhaseLabel,
    required this.nextPhaseMinutes,
  });

  final int minutesSoFar;
  final int roundIndex;
  final int totalRounds;
  final String nextPhaseLabel;
  final int nextPhaseMinutes;

  static const List<int> _extraMinutes = [1, 5, 10];

  void _close(BuildContext context, SessionDecision decision) {
    HapticService.tap();
    Navigator.of(context).pop(decision);
  }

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
              'خلصت جلسة التركيز ⏱',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$minutesSoFar دقيقة • جولة $roundIndex من $totalRounds',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            Text(
              'عايز وقت إضافي؟',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final minutes in _extraMinutes)
                  OutlinedButton(
                    onPressed: () =>
                        _close(context, SessionDecision.extend(minutes)),
                    child: Text('+$minutes دقيقة'),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => _close(context, const SessionDecision.startBreak()),
              child: Text('متابعة للراحة ($nextPhaseLabel $nextPhaseMinutes دقيقة)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _close(context, const SessionDecision.skipBreak()),
              child: const Text('تخطي الراحة'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => _close(context, const SessionDecision.journal()),
              child: const Text('سجّل في يومياتي'),
            ),
          ],
        ),
      ),
    );
  }
}
