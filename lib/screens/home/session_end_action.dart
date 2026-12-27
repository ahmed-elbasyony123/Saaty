import '../../models/app_models.dart';
import '../../services/pomodoro_service.dart';
import '../../services/streak_service.dart';

/// What the end control does on a running session (#169).
///
/// There is one rule for every surface: the desktop card and the full-screen
/// timer both ask this, so a control and its label can never disagree.
enum SessionEndAction {
  /// During a break the end control skips it; no session is involved.
  skipBreak,

  /// A focus session that ends is a session the user has: it is recorded with
  /// its real minutes and earns its XP.
  endSession,

  /// Discarding is only what is left when ending has no other meaning: with
  /// overtime off the phase has already ended by itself at zero, so pressing
  /// end early can only mean "throw this away".
  discardSession,
}

/// The action the end control runs for the current phase and settings.
SessionEndAction sessionEndActionFor({
  required PomodoroPhase phase,
  required bool overtimeEnabled,
}) {
  if (phase != PomodoroPhase.focus) return SessionEndAction.skipBreak;
  return overtimeEnabled
      ? SessionEndAction.endSession
      : SessionEndAction.discardSession;
}

/// The text the end control shows, which must promise the action above.
///
/// A control labelled "إنهاء الجلسة" saves the session. It may never discard
/// one, which is the bug this rule fixes.
String sessionEndLabelFor({
  required PomodoroPhase phase,
  required bool overtimeEnabled,
}) {
  switch (sessionEndActionFor(phase: phase, overtimeEnabled: overtimeEnabled)) {
    case SessionEndAction.skipBreak:
      return 'تخطّي الراحة';
    case SessionEndAction.endSession:
      return 'إنهاء الجلسة';
    case SessionEndAction.discardSession:
      return 'إلغاء الجلسة';
  }
}

/// The body of the cancel confirmation (#169, short-session rule).
///
/// Both branches say the same true thing — the row is written either way. A
/// cancelled session is recorded as cancelled, so telling him it would not be
/// saved was wrong; the difference between the branches is only that a short
/// one is worth calling out by its length.
String cancelSessionConfirmBody({required bool isShortSession}) =>
    isShortSession
        ? 'الجلسة دي أقل من ${countWithUnit(StreakService.minStreakSessionMinutes, 'دقيقة')}، '
            'فهتتسجل في سجل الجلسات كوقت بس — من غير XP ومن غير ما تلمس السلسلة.'
        : 'لو ألغيت الجلسة الآن، هتتسجل في السجل كجلسة ملغية — من غير XP ومن غير ما تلمس السلسلة.';
