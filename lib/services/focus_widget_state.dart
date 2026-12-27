import '../models/app_models.dart';
import 'pomodoro_service.dart';

/// What the home-screen focus widget shows (#168, the display half).
///
/// The widget is a *view* of the session, never a writer: it renders a state
/// this file decides, and the only thing that moves on the widget itself is
/// the `Chronometer` the launcher ticks. Starting, pausing, resuming and
/// ending from the widget stay out of scope until the headless entry point and
/// the single-writer question are settled.
enum FocusWidgetState {
  /// No session on any device.
  idle,

  /// A focus or break phase is counting down on this device.
  running,

  /// A phase is loaded but not counting (paused, or waiting on the
  /// completion screen).
  paused,

  /// Another device owns the live session.
  remote,
}

/// One immutable description of the widget face, built from session state.
class FocusWidgetSnapshot {
  const FocusWidgetSnapshot({
    required this.state,
    required this.kicker,
    required this.button,
    required this.remainingSec,
    required this.endEpochMs,
    required this.showCountdown,
    required this.phase,
  });

  final FocusWidgetState state;

  /// The small teal line above the task title.
  final String kicker;

  /// The pill on the right. It is a launch intent in every state: the widget
  /// opens the app, it does not act on the session.
  final String button;

  final int remainingSec;

  /// Wall-clock end of the running phase, in epoch milliseconds. Null when
  /// nothing is counting. The provider converts it to an `elapsedRealtime`
  /// base, because that clock is the one `Chronometer` runs on.
  final int? endEpochMs;

  final bool showCountdown;

  final PomodoroPhase phase;

  /// Written before every push and compared, so a session that is merely
  /// ticking does not rewrite the widget once a second. The remaining time
  /// only belongs in here when it is frozen, which is exactly when a change
  /// of it is news.
  String get signature {
    final frozen = state == FocusWidgetState.paused ? '$remainingSec' : '';
    return '${state.name}|${phase.name}|${endEpochMs ?? 0}|$frozen|$kicker|$button';
  }
}

/// Builds the widget face from the live session.
///
/// [remoteLeaseStale] is the honest-case guard: an owner whose heartbeat has
/// stopped does not own anything, so the widget goes back to idle rather than
/// showing a countdown nobody is running.
FocusWidgetSnapshot buildFocusWidgetSnapshot({
  required PomodoroPhase phase,
  required bool running,
  required int remainingSec,
  required int? endEpochMs,
  required bool sessionInProgress,
  required bool remoteOwner,
  required bool remoteLeaseStale,
  required int focusMinutes,
}) {
  final planned = focusMinutes <= 0 ? 50 : focusMinutes;
  // The number and its unit travel together (#170): a bare space lets the
  // launcher break «50» and «د» onto two lines in the widget's pill.
  final startLabel = '▶ ابدأ ${countWithUnit(planned, 'د')}';
  const openLabel = 'افتح ساعتي';
  final isBreak = phase == PomodoroPhase.focus ? false : true;
  final remaining = remainingSec < 0 ? 0 : remainingSec;

  FocusWidgetSnapshot idle() => FocusWidgetSnapshot(
        state: FocusWidgetState.idle,
        kicker: 'جلسة التركيز القادمة',
        button: startLabel,
        remainingSec: planned * 60,
        endEpochMs: null,
        showCountdown: false,
        phase: PomodoroPhase.focus,
      );

  if (remoteOwner) {
    if (remoteLeaseStale) return idle();
    final counting = running && endEpochMs != null;
    return FocusWidgetSnapshot(
      state: FocusWidgetState.remote,
      kicker: counting
          ? (isBreak ? 'استراحة على جهاز تاني' : 'شغّالة على جهاز تاني')
          : 'متوقفة على جهاز تاني',
      button: openLabel,
      remainingSec: remaining,
      endEpochMs: counting ? endEpochMs : null,
      showCountdown: counting,
      phase: phase,
    );
  }

  if (running) {
    final counting = endEpochMs != null;
    return FocusWidgetSnapshot(
      state: FocusWidgetState.running,
      kicker: isBreak ? 'استراحة' : 'وقت التركيز',
      button: openLabel,
      remainingSec: remaining,
      endEpochMs: counting ? endEpochMs : null,
      showCountdown: counting,
      phase: phase,
    );
  }

  if (sessionInProgress) {
    return FocusWidgetSnapshot(
      state: FocusWidgetState.paused,
      kicker: isBreak ? 'استراحة متوقفة' : 'متوقفة',
      button: openLabel,
      remainingSec: remaining,
      endEpochMs: null,
      showCountdown: true,
      phase: phase,
    );
  }

  return idle();
}

/// The shared-preference keys the focus widget is drawn from, in the value
/// types `home_widget` actually accepts.
///
/// `home_widget` takes Boolean, Float, String, Double and Int. A Dart `int`
/// past 32 bits arrives on the platform side as a `Long`, which it rejects
/// with an error, and a rejected call aborts the whole push: the widget would
/// simply never update. The end time is epoch milliseconds, so it goes across
/// as a string and the provider parses it back.
Map<String, Object> focusWidgetPrefs(FocusWidgetSnapshot snapshot) => {
      'saaty_focus_state': snapshot.state.name,
      'saaty_focus_kicker': snapshot.kicker,
      'saaty_focus_button': snapshot.button,
      'saaty_focus_end_ms': '${snapshot.endEpochMs ?? 0}',
      'saaty_focus_remaining_sec': snapshot.remainingSec,
      'saaty_focus_show_countdown': snapshot.showCountdown ? 1 : 0,
    };
