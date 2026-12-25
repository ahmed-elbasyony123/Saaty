/// What a running focus session actually did (#92).
///
/// The counts here are measurements taken while the session runs, not values
/// reconstructed when it ends. Every number is nullable at the model layer for
/// one reason: a platform that cannot see a signal must record nothing rather
/// than a zero that looks like a measurement.
///
/// Rules this class keeps, from the ticket's decisions:
///
/// * A pause is counted when the user pauses a running session, and its
///   duration accrues until the session runs again.
/// * Away time is Android only: the app went to the background with the screen
///   still on. Screen off, a locked device and a sleeping machine are never
///   away, and neither is losing focus on desktop.
/// * Unfocused time is desktop only: the window lost focus or was minimised.
///   It is evidence, not absence, so it lives in its own column.
/// * Every open stretch is closed at the session's end, so a pause or an
///   absence that outlives the session cannot accrue past it.
class FocusTelemetryRecorder {
  FocusTelemetryRecorder({required DateTime Function() clock}) : _clock = clock;

  final DateTime Function() _clock;

  int _pauses = 0;
  int _pauseMs = 0;
  int? _pausedAtMs;
  int? _firstPauseAtMs;

  int _aways = 0;
  int _awayMs = 0;
  int? _awayAtMs;

  int _unfocusedMs = 0;
  int? _unfocusedAtMs;

  int _longestRunMs = 0;

  /// When the uninterrupted focus stretch now running began, or null when the
  /// session is paused or has not started.
  int? _runStartMs;

  /// When the focus phase this recorder belongs to began.
  int? _sessionStartMs;

  /// Which platform families participated in this session so a hand-off from
  /// Android to Windows keeps Android's `away` measurements and adds Windows'
  /// `unfocused` measurements instead of nulling out the earlier device.
  bool _sawAndroid = false;
  bool _sawDesktop = false;

  bool get isTracking => _sessionStartMs != null;

  bool get sawAndroid => _sawAndroid;
  bool get sawDesktop => _sawDesktop;

  /// Records that [platform] (`android`, `windows`, `macos`, `linux`, etc.)
  /// ran part of this session.
  void recordPlatform(String? platform) {
    if (platform == null) return;
    if (platform == 'android') {
      _sawAndroid = true;
    } else if (platform == 'windows' ||
        platform == 'macos' ||
        platform == 'linux') {
      _sawDesktop = true;
    }
  }

  /// Starts a fresh recording. Any counters from a previous session are gone.
  void begin({int? atMs, String? platform}) {
    final nowMs = atMs ?? _clock().millisecondsSinceEpoch;
    _sessionStartMs = nowMs;
    _pauses = 0;
    _pauseMs = 0;
    _pausedAtMs = null;
    _firstPauseAtMs = null;
    _aways = 0;
    _awayMs = 0;
    _awayAtMs = null;
    _unfocusedMs = 0;
    _unfocusedAtMs = null;
    _longestRunMs = 0;
    _runStartMs = nowMs;
    _sawAndroid = false;
    _sawDesktop = false;
    recordPlatform(platform);
  }

  void clear() {
    _sessionStartMs = null;
    _runStartMs = null;
    _pausedAtMs = null;
    _awayAtMs = null;
    _unfocusedAtMs = null;
    _sawAndroid = false;
    _sawDesktop = false;
  }

  /// Serializes the in-flight telemetry so a cross-device hand-off preserves
  /// every measurement collected so far. Returns `{}` when not tracking.
  Map<String, dynamic> toJson() {
    if (!isTracking) return const <String, dynamic>{};
    return <String, dynamic>{
      'sessionStartMs': _sessionStartMs,
      'pauses': _pauses,
      'pauseMs': _pauseMs,
      'pausedAtMs': _pausedAtMs,
      'firstPauseAtMs': _firstPauseAtMs,
      'aways': _aways,
      'awayMs': _awayMs,
      'awayAtMs': _awayAtMs,
      'unfocusedMs': _unfocusedMs,
      'unfocusedAtMs': _unfocusedAtMs,
      'longestRunMs': _longestRunMs,
      'runStartMs': _runStartMs,
      'sawAndroid': _sawAndroid,
      'sawDesktop': _sawDesktop,
    };
  }

  /// Restores an in-flight recording produced by [toJson].
  void restoreFromJson(Map<String, dynamic> map) {
    final startMs = (map['sessionStartMs'] as num?)?.toInt();
    if (startMs == null) {
      clear();
      return;
    }
    _sessionStartMs = startMs;
    _pauses = (map['pauses'] as num?)?.toInt() ?? 0;
    _pauseMs = (map['pauseMs'] as num?)?.toInt() ?? 0;
    _pausedAtMs = (map['pausedAtMs'] as num?)?.toInt();
    _firstPauseAtMs = (map['firstPauseAtMs'] as num?)?.toInt();
    _aways = (map['aways'] as num?)?.toInt() ?? 0;
    _awayMs = (map['awayMs'] as num?)?.toInt() ?? 0;
    _awayAtMs = (map['awayAtMs'] as num?)?.toInt();
    _unfocusedMs = (map['unfocusedMs'] as num?)?.toInt() ?? 0;
    _unfocusedAtMs = (map['unfocusedAtMs'] as num?)?.toInt();
    _longestRunMs = (map['longestRunMs'] as num?)?.toInt() ?? 0;
    _runStartMs = (map['runStartMs'] as num?)?.toInt();
    _sawAndroid = map['sawAndroid'] == true;
    _sawDesktop = map['sawDesktop'] == true;
  }

  /// Prepares the recorder for handing the session to another device.
  ///
  /// Closes any open away/unfocused stretches at [atMs] because the old device
  /// can no longer observe them, without counting a pause and without closing
  /// the uninterrupted focus run: changing devices is not pausing.
  void transferOut({int? atMs}) {
    if (!isTracking) return;
    final nowMs = atMs ?? _clock().millisecondsSinceEpoch;
    final awayAt = _awayAtMs;
    if (awayAt != null) {
      if (nowMs > awayAt) _awayMs += nowMs - awayAt;
      _awayAtMs = null;
    }
    final unfocusedAt = _unfocusedAtMs;
    if (unfocusedAt != null) {
      if (nowMs > unfocusedAt) _unfocusedMs += nowMs - unfocusedAt;
      _unfocusedAtMs = null;
    }
  }

  /// The user paused a running session.
  void pause({int? atMs}) {
    if (!isTracking) return;
    final nowMs = atMs ?? _clock().millisecondsSinceEpoch;
    _closeRun(nowMs);
    if (_pausedAtMs != null) return; // already paused: one pause, one count
    _pauses += 1;
    _firstPauseAtMs ??= nowMs;
    _pausedAtMs = nowMs;
  }

  /// The session is running again after a pause.
  void resume({int? atMs}) {
    if (!isTracking) return;
    final nowMs = atMs ?? _clock().millisecondsSinceEpoch;
    final pausedAt = _pausedAtMs;
    if (pausedAt == null) {
      // Not resuming from a pause, so this is a first start: the run begins
      // now rather than at whatever the previous stretch left behind.
      _runStartMs ??= nowMs;
      return;
    }
    // Same guard as `freeze`: a backwards clock must not throw here either.
    if (nowMs > pausedAt) _pauseMs += nowMs - pausedAt;
    _pausedAtMs = null;
    _runStartMs = nowMs;
  }

  /// Android: the app went to the background with the screen on.
  void awayStart({int? atMs}) {
    if (!isTracking || _awayAtMs != null) return;
    _sawAndroid = true;
    final nowMs = atMs ?? _clock().millisecondsSinceEpoch;
    _aways += 1;
    _awayAtMs = nowMs;
  }

  /// The app is back in front.
  void awayEnd({int? atMs}) {
    final awayAt = _awayAtMs;
    if (awayAt == null) return;
    final nowMs = atMs ?? _clock().millisecondsSinceEpoch;
    if (nowMs > awayAt) _awayMs += nowMs - awayAt;
    _awayAtMs = null;
  }

  /// Desktop: the window lost focus or was minimised.
  void unfocusedStart({int? atMs}) {
    if (!isTracking || _unfocusedAtMs != null) return;
    _sawDesktop = true;
    _unfocusedAtMs = atMs ?? _clock().millisecondsSinceEpoch;
  }

  /// Desktop: the window is back in front.
  void unfocusedEnd({int? atMs}) {
    final startedAt = _unfocusedAtMs;
    if (startedAt == null) return;
    final nowMs = atMs ?? _clock().millisecondsSinceEpoch;
    if (nowMs > startedAt) _unfocusedMs += nowMs - startedAt;
    _unfocusedAtMs = null;
  }

  void _closeRun(int atMs) {
    final runStart = _runStartMs;
    if (runStart == null) return;
    final runMs = atMs - runStart;
    if (runMs > _longestRunMs) _longestRunMs = runMs;
    _runStartMs = null;
  }

  /// The measured signals, with every open stretch closed at [endedAtMs].
  ///
  /// Returns null when the recorder never began a session, which is how a row
  /// that was never measured ends up with nulls rather than zeros.
  SessionSignals? freeze({required int endedAtMs}) {
    if (_sessionStartMs == null) return null;
    // Close what is still open, capped at the end of the session: a pause or
    // an absence that outlives the session cannot accrue past it.
    // A device clock that moves backwards (an NTP correction, a manual clock,
    // a DST jump) makes the stretch negative, and `clamp(0, negative)` throws
    // an ArgumentError because the lower bound is above the upper one. That is
    // a crash in the middle of writing a session, so each of these is a guard
    // rather than a clamp: a stretch that did not happen adds nothing.
    final pausedAt = _pausedAtMs;
    if (pausedAt != null) {
      if (endedAtMs > pausedAt) _pauseMs += endedAtMs - pausedAt;
      _pausedAtMs = null;
    }
    final awayAt = _awayAtMs;
    if (awayAt != null) {
      if (endedAtMs > awayAt) _awayMs += endedAtMs - awayAt;
      _awayAtMs = null;
    }
    final unfocusedAt = _unfocusedAtMs;
    if (unfocusedAt != null) {
      if (endedAtMs > unfocusedAt) _unfocusedMs += endedAtMs - unfocusedAt;
      _unfocusedAtMs = null;
    }
    _closeRun(endedAtMs);

    final firstPause = _firstPauseAtMs;
    final firstPauseSec =
        firstPause == null ? null : (firstPause - _sessionStartMs!) ~/ 1000;
    return SessionSignals(
      pauseCount: _pauses,
      totalPauseSec: _pauseMs ~/ 1000,
      // No pause is not a pause at zero seconds: only a real pause gets a
      // number here. A negative one means the clock moved, which is not a
      // measurement of anything, so it reads null too.
      timeToFirstPauseSec: firstPauseSec == null || firstPauseSec < 0
          ? null
          : firstPauseSec.clamp(0, 24 * 3600),
      longestFocusSec: _longestRunMs ~/ 1000,
      awayCount: _aways,
      awaySec: _awayMs ~/ 1000,
      unfocusedSec: _unfocusedMs ~/ 1000,
      measuredAway: _sawAndroid,
      measuredUnfocused: _sawDesktop,
    );
  }
}

/// One session's measured signals, as they go onto the row.
class SessionSignals {
  const SessionSignals({
    required this.pauseCount,
    required this.totalPauseSec,
    required this.timeToFirstPauseSec,
    required this.longestFocusSec,
    required this.awayCount,
    required this.awaySec,
    required this.unfocusedSec,
    this.measuredAway = false,
    this.measuredUnfocused = false,
  });

  final int pauseCount;
  final int totalPauseSec;
  final int? timeToFirstPauseSec;
  final int longestFocusSec;
  final int awayCount;
  final int awaySec;
  final int unfocusedSec;
  final bool measuredAway;
  final bool measuredUnfocused;
}
