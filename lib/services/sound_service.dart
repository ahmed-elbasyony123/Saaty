import 'dart:io' show Platform;
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Studio-quality procedural polyphonic sound-effects engine (pure-Dart 16-bit
/// PCM WAV synthesis played via [AudioPlayer] `BytesSource`).
///
/// Supports multi-layered chords, harmonic bell overtones, warm Rhodes/FM
/// tones, mechanical clock ticks, wooden percussive clicks, filtered noise
/// bursts (flames/whooshes), sub-bass heartbeats, and harp glissandos—working
/// 100% offline with zero external audio assets.
class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();

  static const String prefsKey = 'saaty_sounds_enabled';
  static const int _sampleRate = 22050;

  bool _enabled = true;
  bool get enabled => _enabled;

  AudioPlayer? _player;
  AudioPlayer? _tickPlayer;
  AudioPlayer? _bigYahuPlayer;
  bool _bigYahuPlaying = false;
  bool get isBigYahuPlaying => _bigYahuPlaying;
  final Map<String, Uint8List> _cache = {};

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(prefsKey) ?? true;
    } catch (_) {
      _enabled = true;
    }
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, value);
    } catch (_) {}
  }

  AudioPlayer _createPlayer() {
    final p = AudioPlayer();
    p.setReleaseMode(ReleaseMode.stop);
    if (Platform.isAndroid) {
    p.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: false,
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.assistanceSonification,
          audioFocus: AndroidAudioFocus.none,
        ),
      ),
    );
    }
    return p;
  }

  AudioPlayer _getPlayer() => _player ??= _createPlayer();
  AudioPlayer _getTickPlayer() => _tickPlayer ??= _createPlayer();

  Future<void> _play(
    String key,
    Uint8List Function() builder, {
    double volume = 0.82,
    bool useTickChannel = false,
  }) async {
    if (!_enabled) return;
    try {
      final bytes = _cache.putIfAbsent(key, builder);
      final player = useTickChannel ? _getTickPlayer() : _getPlayer();
      await player.stop();
      await player.play(BytesSource(bytes), volume: volume);
    } catch (_) {
      // Never crash UI if audio device is unavailable (e.g. unit tests).
    }
  }


  // ---------------------------------------------------------------------------
  // Mythic Big yahu Theme Audio (Plays full 22s track until user takes action)
  // ---------------------------------------------------------------------------

  static Future<void> playBigYahuTheme() async {
    if (!instance._enabled) return;
    try {
      await stopBigYahuThemeImmediate();
      final p = instance._bigYahuPlayer ??= AudioPlayer()
        ..setReleaseMode(ReleaseMode.stop);
      instance._bigYahuPlaying = true;
      p.onPlayerComplete.listen((_) {
        instance._bigYahuPlaying = false;
      });
      await p.setVolume(1.0);
      try {
        await p.play(AssetSource('sounds/big_yahu.mp3'));
      } catch (_) {
        await p.play(AssetSource('sounds/big_yahu.wav'));
      }
    } catch (_) {
      instance._bigYahuPlaying = false;
    }
  }

  static Future<void> stopBigYahuThemeImmediate() async {
    instance._bigYahuPlaying = false;
    try {
      await instance._bigYahuPlayer?.stop();
    } catch (_) {}
  }

  static Future<void> stopBigYahuThemeFadeOut() async {
    if (!instance._bigYahuPlaying) return;
    instance._bigYahuPlaying = false;
    final p = instance._bigYahuPlayer;
    if (p == null) return;
    try {
      for (double v = 0.8; v >= 0.0; v -= 0.2) {
        await p.setVolume(v.clamp(0.0, 1.0));
        await Future<void>.delayed(const Duration(milliseconds: 55));
      }
      await p.stop();
      await p.setVolume(1.0);
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // UI & Navigation Sounds
  // ---------------------------------------------------------------------------

  /// Crisp tactile wooden pop.
  static void tap() {
    unawaited(
      instance._play(
        'tap_v2',
        () {
          final m = _Mixer(0.055);
          m.addTone(0.0, 0.045, 720, 0.24, endFreq: 480, wave: _Wave.triangle);
          m.addTone(0.0, 0.018, 1650, 0.12, wave: _Wave.sine);
          return m.toWav();
        },
        volume: 0.55,
        useTickChannel: true,
      ),
    );
  }

  /// Clean harmonic selection ping.
  static void select() {
    unawaited(
      instance._play(
        'select_v2',
        () {
          final m = _Mixer(0.09);
          m.addTone(0.0, 0.08, 880, 0.22, endFreq: 1046.5, wave: _Wave.sine);
          m.addTone(0.0, 0.06, 1760, 0.08, wave: _Wave.sine);
          return m.toWav();
        },
        volume: 0.60,
        useTickChannel: true,
      ),
    );
  }

  /// Playful twin alarm-bell ring (when tapping Saaty on Home).
  static void bellRing() {
    unawaited(
      instance._play(
        'bell_ring_v2',
        () {
          final m = _Mixer(0.55);
          for (int i = 0; i < 4; i++) {
            final t = i * 0.068;
            m.addBell(t, 0.22, i.isEven ? 1567.98 : 1760.0, 0.28);
          }
          return m.toWav();
        },
        volume: 0.75,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Pomodoro Lifecycle Sounds
  // ---------------------------------------------------------------------------

  /// Confident mechanical click + ascending warm teal focus chime.
  static void focusStart() {
    unawaited(
      instance._play(
        'focus_start_v2',
        () {
          final m = _Mixer(0.62);
          // Crisp mechanical start click
          m.addWoodClick(0.0, 0.30, pitch: 980);
          // Warm ascending C5 -> E5 -> G5 Rhodes bloom
          m.addRhodes(0.04, 0.26, 523.25, 0.34);
          m.addRhodes(0.12, 0.30, 659.25, 0.36);
          m.addRhodes(0.21, 0.38, 783.99, 0.42);
          m.addBell(0.22, 0.36, 1567.98, 0.14);
          return m.toWav();
        },
        volume: 0.85,
      ),
    );
  }

  /// Soft descending muted Rhodes chord when pausing or resetting.
  static void focusPause() {
    unawaited(
      instance._play(
        'focus_pause_v2',
        () {
          final m = _Mixer(0.38);
          m.addRhodes(0.0, 0.18, 587.33, 0.32); // D5
          m.addRhodes(0.09, 0.26, 440.00, 0.30); // A4
          m.addTone(0.09, 0.24, 329.63, 0.16, wave: _Wave.sine); // E4
          return m.toWav();
        },
        volume: 0.72,
      ),
    );
  }

  /// Subtle crisp mechanical alarm-clock tick (final countdown seconds).
  static void pomodoroTick() {
    unawaited(
      instance._play(
        'pomo_tick_v2',
        () {
          final m = _Mixer(0.07);
          m.addWoodClick(0.0, 0.38, pitch: 1450);
          m.addTone(0.0, 0.03, 2900, 0.10, wave: _Wave.sine);
          return m.toWav();
        },
        volume: 0.55,
        useTickChannel: true,
      ),
    );
  }

  /// Relaxing descending marimba/Rhodes breeze when a Break starts.
  static void breakStart() {
    unawaited(
      instance._play(
        'break_start_v2',
        () {
          final m = _Mixer(0.78);
          // Warm Am7 / Cmaj7 exhale: E5 -> D5 -> B4 -> G4
          m.addRhodes(0.0, 0.30, 659.25, 0.32);
          m.addRhodes(0.11, 0.32, 587.33, 0.30);
          m.addRhodes(0.22, 0.38, 493.88, 0.32);
          m.addRhodes(0.34, 0.42, 392.00, 0.34);
          m.addTone(0.34, 0.42, 261.63, 0.20, wave: _Wave.sine);
          return m.toWav();
        },
        volume: 0.80,
      ),
    );
  }

  /// Bright energetic double wake-up chime when a Break finishes (back to focus!).
  static void breakEnd() {
    unawaited(
      instance._play(
        'break_end_v2',
        () {
          final m = _Mixer(0.76);
          m.addBell(0.0, 0.28, 783.99, 0.36); // G5
          m.addRhodes(0.0, 0.25, 523.25, 0.28); // C5
          m.addBell(0.18, 0.48, 1046.50, 0.44); // C6
          m.addRhodes(0.18, 0.44, 659.25, 0.30); // E5
          m.addBell(0.28, 0.42, 1318.51, 0.26); // E6 shimmer
          return m.toWav();
        },
        volume: 0.88,
      ),
    );
  }

  /// Rich Maj9 synth completion chord + golden bell resonance for Pomodoro end.
  static void pomodoroComplete() {
    unawaited(
      instance._play(
        'pomo_complete_v2',
        () {
          final m = _Mixer(1.25);
          // Warm triumphant Fmaj9 arpeggio + chord bloom
          final chord = [349.23, 440.00, 523.25, 659.25, 783.99]; // F4 A4 C5 E5 G5
          for (int i = 0; i < chord.length; i++) {
            m.addRhodes(0.04 + i * 0.055, 0.85, chord[i], 0.26);
          }
          m.addBell(0.28, 0.80, 1046.50, 0.32); // C6 bell
          m.addBell(0.42, 0.72, 1318.51, 0.24); // E6 sparkle
          return m.toWav();
        },
        volume: 0.88,
      ),
    );
  }

  /// Grand celebratory fanfare when all Pomodoro rounds in a cycle complete.
  static void cycleComplete() {
    unawaited(
      instance._play(
        'cycle_complete_v2',
        () {
          final m = _Mixer(1.55);
          m.addRhodes(0.0, 0.22, 523.25, 0.34); // C5
          m.addRhodes(0.11, 0.22, 659.25, 0.36); // E5
          m.addRhodes(0.22, 0.24, 783.99, 0.38); // G5
          m.addRhodes(0.35, 0.95, 1046.50, 0.40); // C6
          // Supporting major chord
          m.addRhodes(0.35, 0.95, 523.25, 0.24);
          m.addRhodes(0.35, 0.95, 659.25, 0.22);
          m.addRhodes(0.35, 0.95, 783.99, 0.22);
          // Celebratory bell shimmer
          m.addBell(0.38, 0.80, 1567.98, 0.26);
          m.addBell(0.55, 0.85, 2093.00, 0.22);
          return m.toWav();
        },
        volume: 0.92,
      ),
    );
  }

  /// Calm magnetic bell ping when Flip-to-Focus triggers.
  static void flipDetected() {
    unawaited(
      instance._play(
        'flip_v2',
        () {
          final m = _Mixer(0.44);
          m.addBell(0.0, 0.18, 587.33, 0.32);
          m.addBell(0.10, 0.32, 880.00, 0.38);
          return m.toWav();
        },
        volume: 0.78,
      ),
    );
  }

  /// Warm celebratory fanfare arpeggio.
  static void celebrate() {
    unawaited(
      instance._play(
        'celebrate_v2',
        () {
          final m = _Mixer(0.95);
          m.addRhodes(0.0, 0.20, 523.25, 0.35);
          m.addRhodes(0.09, 0.20, 659.25, 0.38);
          m.addRhodes(0.18, 0.22, 783.99, 0.40);
          m.addRhodes(0.28, 0.60, 1046.50, 0.44);
          m.addBell(0.29, 0.56, 1567.98, 0.22);
          return m.toWav();
        },
        volume: 0.86,
      ),
    );
  }

  /// Bright double sparkle when checking off a subtask/milestone.
  static void milestoneDone() {
    unawaited(
      instance._play(
        'milestone_v2',
        () {
          final m = _Mixer(0.42);
          m.addBell(0.0, 0.16, 880.00, 0.30);
          m.addBell(0.09, 0.30, 1318.51, 0.36);
          return m.toWav();
        },
        volume: 0.78,
      ),
    );
  }

  /// Urgent low double warning pulse (e.g. leaving app during Strict Mode).
  static void warning() {
    unawaited(
      instance._play(
        'warning_v2',
        () {
          final m = _Mixer(0.46);
          m.addTone(0.0, 0.14, 293.66, 0.44, endFreq: 260, wave: _Wave.sawSoft);
          m.addTone(0.20, 0.22, 220.00, 0.48, endFreq: 185, wave: _Wave.sawSoft);
          return m.toWav();
        },
        volume: 0.84,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4 Distinct Duolingo-Style Cutscene Soundscapes
  // ---------------------------------------------------------------------------

  /// Cutscene 1: Streak Flame Ignition (whoosh + twin bell ring + warm fanfare).
  static void cutsceneStreakFlame() {
    unawaited(
      instance._play(
        'cs_streak_flame_v2',
        () {
          final m = _Mixer(1.85);
          // 1) Flame ignition whoosh (filtered noise + rising low warmth)
          m.addNoiseBurst(0.05, 0.45, 0.28, lowPassAlpha: 0.14);
          m.addTone(0.05, 0.40, 140, 0.28, endFreq: 380, wave: _Wave.triangle);
          // 2) Twin golden alarm bell ring
          for (int i = 0; i < 4; i++) {
            m.addBell(0.38 + i * 0.065, 0.22, i.isEven ? 1567.98 : 1760.0, 0.26);
          }
          // 3) Warm ascending Duolingo victory fanfare
          m.addRhodes(0.62, 0.24, 523.25, 0.36); // C5
          m.addRhodes(0.74, 0.24, 659.25, 0.38); // E5
          m.addRhodes(0.86, 0.26, 783.99, 0.40); // G5
          m.addRhodes(0.99, 0.80, 1046.50, 0.45); // C6
          m.addRhodes(0.99, 0.80, 523.25, 0.22);
          m.addRhodes(0.99, 0.80, 783.99, 0.22);
          m.addBell(1.01, 0.72, 1567.98, 0.24);
          return m.toWav();
        },
        volume: 0.90,
      ),
    );
  }

  /// Cutscene 2: Pomodoro Victory (2 clock ticks + visor swoosh + Maj9 synth).
  static void cutscenePomodoroVictory() {
    unawaited(
      instance._play(
        'cs_pomo_victory_v2',
        () {
          final m = _Mixer(1.75);
          // Final 2 mechanical ticks
          m.addWoodClick(0.05, 0.42, pitch: 1350);
          m.addWoodClick(0.34, 0.46, pitch: 1550);
          // Visor flip-up swoosh
          m.addTone(0.56, 0.16, 420, 0.18, endFreq: 1200, wave: _Wave.sine);
          // Triumphant Maj9 chord bloom
          final notes = [349.23, 440.00, 523.25, 659.25, 783.99];
          for (int i = 0; i < notes.length; i++) {
            m.addRhodes(0.64 + i * 0.05, 0.98, notes[i], 0.28);
          }
          m.addBell(0.88, 0.78, 1046.50, 0.30);
          m.addBell(1.05, 0.65, 1318.51, 0.24);
          return m.toWav();
        },
        volume: 0.90,
      ),
    );
  }

  /// Cutscene 3: Time-Rewind Streak Repair (heartbeat + reverse swoosh + harp).
  static void cutsceneTimeRewind() {
    unawaited(
      instance._play(
        'cs_time_rewind_v2',
        () {
          final m = _Mixer(2.15);
          // Tense heartbeat: lub-dub ... lub-dub
          m.addTone(0.05, 0.12, 85, 0.55, endFreq: 48, wave: _Wave.sine);
          m.addTone(0.20, 0.10, 72, 0.42, endFreq: 44, wave: _Wave.sine);
          m.addTone(0.52, 0.12, 92, 0.58, endFreq: 50, wave: _Wave.sine);
          m.addTone(0.66, 0.10, 78, 0.44, endFreq: 46, wave: _Wave.sine);
          // Golden time-rewind swoosh
          m.addNoiseBurst(0.82, 0.35, 0.22, lowPassAlpha: 0.22);
          m.addTone(0.82, 0.34, 980, 0.24, endFreq: 320, wave: _Wave.triangle);
          // Ascending magical harp glissando (C5 pentatonic up to C7)
          const harp = [
            523.25,
            587.33,
            659.25,
            783.99,
            880.00,
            1046.50,
            1174.66,
            1318.51,
            1567.98,
          ];
          for (int i = 0; i < harp.length; i++) {
            m.addBell(1.12 + i * 0.062, 0.46, harp[i], 0.24);
          }
          m.addRhodes(1.52, 0.58, 1046.50, 0.34);
          return m.toWav();
        },
        volume: 0.90,
      ),
    );
  }

  /// Cutscene 4: Treasure Chest + Golden Crown (accelerating shakes + burst + ding).
  static void cutsceneTreasureChest() {
    unawaited(
      instance._play(
        'cs_treasure_chest_v2',
        () {
          final m = _Mixer(2.10);
          // Accelerating wooden chest shakes
          const shakeTimes = [0.08, 0.28, 0.44, 0.57, 0.67, 0.75];
          for (int i = 0; i < shakeTimes.length; i++) {
            m.addWoodClick(shakeTimes[i], 0.38 + i * 0.04, pitch: 520 + i * 75);
          }
          // Chest lid blasts open!
          m.addNoiseBurst(0.84, 0.26, 0.30, lowPassAlpha: 0.30);
          m.addRhodes(0.86, 0.85, 523.25, 0.30);
          m.addRhodes(0.86, 0.85, 659.25, 0.28);
          m.addRhodes(0.86, 0.85, 783.99, 0.28);
          m.addRhodes(0.92, 0.82, 1046.50, 0.34);
          // Cascading golden coin tinks
          const coins = [1760.0, 2093.0, 1975.5, 2349.3, 2637.0];
          for (int i = 0; i < coins.length; i++) {
            m.addBell(0.98 + i * 0.085, 0.28, coins[i], 0.20);
          }
          // Regal golden crown drops onto Saaty's head
          m.addBell(1.48, 0.58, 1567.98, 0.38);
          m.addBell(1.54, 0.52, 2093.00, 0.32);
          return m.toWav();
        },
        volume: 0.92,
      ),
    );
  }
}

enum _Wave { sine, triangle, sawSoft }

/// Polyphonic floating-point PCM mixer with soft saturation limiter.
class _Mixer {
  final Float64List _buf;
  final int _sr;
  final Random _rng = Random(42);

  _Mixer(double durationSec, {int sampleRate = 22050})
      : _sr = sampleRate,
        _buf = Float64List((durationSec * sampleRate).ceil());

  void addTone(
    double startSec,
    double durSec,
    double startFreq,
    double amp, {
    double? endFreq,
    _Wave wave = _Wave.sine,
    double attackRatio = 0.06,
    double decayPow = 1.6,
  }) {
    final s0 = (startSec * _sr).round();
    final len = (durSec * _sr).round();
    if (len <= 0) return;
    final fEnd = endFreq ?? startFreq;
    double phase = 0;
    for (int i = 0; i < len; i++) {
      final idx = s0 + i;
      if (idx < 0 || idx >= _buf.length) continue;
      final p = i / len;
      final freq = startFreq + (fEnd - startFreq) * p;
      phase += 2 * pi * freq / _sr;
      final attack = p < attackRatio ? (p / attackRatio) : 1.0;
      final decay = pow(1.0 - p, decayPow).toDouble();
      final env = attack * decay * amp;
      double v;
      switch (wave) {
        case _Wave.sine:
          v = sin(phase);
          break;
        case _Wave.triangle:
          v = (2.0 / pi) * asin(sin(phase));
          break;
        case _Wave.sawSoft:
          v = 0.65 * sin(phase) +
              0.25 * sin(2 * phase) +
              0.10 * sin(3 * phase);
          break;
      }
      _buf[idx] += v * env;
    }
  }

  /// Warm electric-piano / Rhodes tone with rich harmonic bloom.
  void addRhodes(double startSec, double durSec, double freq, double amp) {
    addTone(startSec, durSec, freq, amp * 0.72, attackRatio: 0.03, decayPow: 1.5);
    addTone(startSec, durSec * 0.75, freq * 2.0, amp * 0.22,
        attackRatio: 0.02, decayPow: 2.2);
    addTone(startSec, durSec * 0.35, freq * 3.0, amp * 0.09,
        attackRatio: 0.015, decayPow: 3.0);
  }

  /// Crisp metallic golden bell with glassy inharmonic overtones.
  void addBell(double startSec, double durSec, double freq, double amp) {
    addTone(startSec, durSec, freq, amp * 0.65, attackRatio: 0.01, decayPow: 2.3);
    addTone(startSec, durSec * 0.6, freq * 2.0, amp * 0.24,
        attackRatio: 0.01, decayPow: 2.8);
    addTone(startSec, durSec * 0.35, freq * 2.756, amp * 0.14,
        attackRatio: 0.01, decayPow: 3.4);
  }

  /// Percussive wooden click / mechanical clock tick.
  void addWoodClick(double startSec, double amp, {double pitch = 900}) {
    addTone(
      startSec,
      0.036,
      pitch,
      amp,
      endFreq: pitch * 0.55,
      wave: _Wave.triangle,
      attackRatio: 0.04,
      decayPow: 3.2,
    );
    addTone(
      startSec,
      0.014,
      pitch * 2.4,
      amp * 0.35,
      wave: _Wave.sine,
      attackRatio: 0.05,
      decayPow: 3.5,
    );
  }

  /// Filtered noise burst for flames / magical swooshes.
  void addNoiseBurst(
    double startSec,
    double durSec,
    double amp, {
    double lowPassAlpha = 0.2,
  }) {
    final s0 = (startSec * _sr).round();
    final len = (durSec * _sr).round();
    if (len <= 0) return;
    double lp = 0;
    for (int i = 0; i < len; i++) {
      final idx = s0 + i;
      if (idx < 0 || idx >= _buf.length) continue;
      final p = i / len;
      final attack = p < 0.18 ? (p / 0.18) : 1.0;
      final decay = pow(1.0 - p, 1.5).toDouble();
      final white = _rng.nextDouble() * 2.0 - 1.0;
      lp += lowPassAlpha * (white - lp);
      _buf[idx] += lp * attack * decay * amp;
    }
  }

  Uint8List toWav() {
    final dataSize = _buf.length * 2;
    final byteData = ByteData(44 + dataSize);

    void writeStr(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        byteData.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeStr(0, 'RIFF');
    byteData.setUint32(4, 36 + dataSize, Endian.little);
    writeStr(8, 'WAVE');
    writeStr(12, 'fmt ');
    byteData.setUint32(16, 16, Endian.little);
    byteData.setUint16(20, 1, Endian.little);
    byteData.setUint16(22, 1, Endian.little);
    byteData.setUint32(24, _sr, Endian.little);
    byteData.setUint32(28, _sr * 2, Endian.little);
    byteData.setUint16(32, 2, Endian.little);
    byteData.setUint16(34, 16, Endian.little);
    writeStr(36, 'data');
    byteData.setUint32(40, dataSize, Endian.little);

    var offset = 44;
    for (int i = 0; i < _buf.length; i++) {
      // Soft limiter (tanh approximation) to prevent harsh clipping
      final x = _buf[i].clamp(-3.0, 3.0);
      final soft = x / (1.0 + 0.35 * x.abs());
      final sample = (soft * 32000).round().clamp(-32768, 32767);
      byteData.setInt16(offset, sample, Endian.little);
      offset += 2;
    }
    return byteData.buffer.asUint8List();
  }
}
