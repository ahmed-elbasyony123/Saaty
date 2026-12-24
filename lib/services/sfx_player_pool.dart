/// A small pool of audio players for rapid UI sound effects.
///
/// The pool is deliberately free of `audioplayers` types: [create] and
/// [release] are injected, so the sizing, reuse and disposal rules can be
/// unit tested without a platform audio plugin (#28).
///
/// Reuse is least-recently-used rather than strictly round-robin: the player
/// that has been idle longest is the one whose sound has most likely finished,
/// so a `pomodoroTick` overlapping the tail of a `tap` never truncates the tap
/// and no sound starts on a player that is still mid-effect.
class SfxPlayerPool<T extends Object> {
  SfxPlayerPool({
    required T Function() create,
    required Future<void> Function(T player) release,
    int capacity = defaultCapacity,
  })  : assert(capacity > 0, 'capacity must be at least one player'),
        _create = create,
        _release = release,
        _capacity = capacity;

  /// Players kept warm for rapid SFX (`tap`, `select`, `pomodoroTick`). Three
  /// lets a short effect overlap the tail of the previous one without cutting
  /// either off, and bounds the native players Windows Media Foundation holds.
  static const int defaultCapacity = 3;

  final T Function() _create;
  final Future<void> Function(T player) _release;
  final int _capacity;

  final List<T> _players = <T>[];
  final List<int> _lastUsed = <int>[];
  int _clock = 0;
  bool _disposed = false;

  int get capacity => _capacity;

  /// Players created so far, which never exceeds [capacity].
  int get length => _players.length;

  bool get isDisposed => _disposed;

  /// The live players, oldest first. Read-only view for diagnostics and tests.
  List<T> get players => List<T>.unmodifiable(_players);

  /// Returns the player to play the next effect on.
  ///
  /// Creates a player while the pool is still growing, then reuses the
  /// longest-idle one. Throws [StateError] once [dispose] ran, and propagates a
  /// failure from [create] so the caller can fail the sound silently instead of
  /// caching a broken player.
  T checkout() {
    if (_disposed) {
      throw StateError('SfxPlayerPool.checkout() called after dispose()');
    }
    _clock++;
    if (_players.length < _capacity) {
      final player = _create();
      _players.add(player);
      _lastUsed.add(_clock);
      return player;
    }
    var oldest = 0;
    for (var i = 1; i < _players.length; i++) {
      if (_lastUsed[i] < _lastUsed[oldest]) {
        oldest = i;
      }
    }
    _lastUsed[oldest] = _clock;
    return _players[oldest];
  }

  /// Releases every player exactly once. A failing release is swallowed so a
  /// dead audio device can never block shutdown, and calling this twice is a
  /// no-op.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final players = List<T>.of(_players);
    _players.clear();
    _lastUsed.clear();
    for (final player in players) {
      try {
        await _release(player);
      } catch (_) {
        // The player is already gone; nothing left to release.
      }
    }
  }
}
