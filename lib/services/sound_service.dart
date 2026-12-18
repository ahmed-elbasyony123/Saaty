import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Procedural sound-effects engine (pure-Dart PCM WAV synthesis played via
/// [AudioPlayer] `BytesSource`). Produces clean, zero-asset UI & focus chimes
/// equivalent to Web Audio API oscillators, working natively offline on Android.
class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();

  static const String prefsKey = 'saaty_sounds_enabled';
  static const int _sampleRate = 22050;

  bool _enabled = true;
  bool get enabled => _enabled;

  AudioPlayer? _player;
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

  AudioPlayer _getPlayer() {
    if (_player != null) return _player!;
    final p = AudioPlayer();
    p.setReleaseMode(ReleaseMode.stop);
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
    _player = p;
    return p;
  }

  Future<void> _play(String key, Uint8List Function() builder) async {
    if (!_enabled) return;
    try {
      final bytes = _cache.putIfAbsent(key, builder);
      final player = _getPlayer();
      await player.stop();
      await player.play(BytesSource(bytes), volume: 0.75);
    } catch (_) {
      // Never crash UI if audio device is unavailable (e.g. unit tests).
    }
  }

  /// Soft tactile UI click.
  static void tap() {
    unawaited(
      instance._play(
        'tap',
        () => _synthSequence([_Tone(660, 0.03, 0.25)]),
      ),
    );
  }

  /// Crisp selection pop.
  static void select() {
    unawaited(
      instance._play(
        'select',
        () => _synthSequence([_Tone(880, 0.028, 0.22)]),
      ),
    );
  }

  /// Warm ascending chime when starting a focus session.
  static void focusStart() {
    unawaited(
      instance._play(
        'focus_start',
        () => _synthSequence([
          _Tone(523.25, 0.11, 0.45), // C5
          _Tone(783.99, 0.18, 0.50), // G5
        ]),
      ),
    );
  }

  /// Gentle descending chime when pausing or stopping.
  static void focusPause() {
    unawaited(
      instance._play(
        'focus_pause',
        () => _synthSequence([
          _Tone(659.25, 0.10, 0.35), // E5
          _Tone(440.00, 0.15, 0.35), // A4
        ]),
      ),
    );
  }

  /// Calm bell ping when Flip-to-Focus triggers.
  static void flipDetected() {
    unawaited(
      instance._play(
        'flip',
        () => _synthSequence([
          _Tone(587.33, 0.09, 0.40), // D5
          _Tone(880.00, 0.20, 0.45), // A5
        ]),
      ),
    );
  }

  /// Celebratory fanfare arpeggio when completing a Pomodoro or streak!
  static void celebrate() {
    unawaited(
      instance._play(
        'celebrate',
        () => _synthSequence([
          _Tone(523.25, 0.10, 0.50), // C5
          _Tone(659.25, 0.10, 0.52), // E5
          _Tone(783.99, 0.11, 0.55), // G5
          _Tone(1046.50, 0.28, 0.62), // C6
        ]),
      ),
    );
  }

  /// Pomodoro session complete chime.
  static void pomodoroComplete() {
    celebrate();
  }

  /// Bright double sparkle when checking off a subtask/milestone.
  static void milestoneDone() {
    unawaited(
      instance._play(
        'milestone',
        () => _synthSequence([
          _Tone(659.25, 0.08, 0.42), // E5
          _Tone(987.77, 0.16, 0.48), // B5
        ]),
      ),
    );
  }

  /// Low warning double tone (e.g. leaving app during Hard Mode).
  static void warning() {
    unawaited(
      instance._play(
        'warning',
        () => _synthSequence([
          _Tone(293.66, 0.12, 0.55), // D4
          _Tone(0, 0.05, 0),
          _Tone(220.00, 0.18, 0.55), // A3
        ]),
      ),
    );
  }

  /// Generates a valid 16-bit mono PCM WAV buffer from a sequence of tones.
  static Uint8List _synthSequence(List<_Tone> tones) {
    final samples = <int>[];
    for (final t in tones) {
      final count = (t.durationSec * _sampleRate).round();
      for (int i = 0; i < count; i++) {
        if (t.freqHz <= 0) {
          samples.add(0);
          continue;
        }
        final progress = i / count;
        // Smooth attack (first 10%) and exponential decay tail
        final attack = progress < 0.10 ? (progress / 0.10) : 1.0;
        final decay = pow(1.0 - progress, 1.35).toDouble();
        final env = attack * decay * t.volume;
        final time = i / _sampleRate;
        // Fundamental sine + gentle second harmonic for warmth
        final wave =
            0.82 * sin(2 * pi * t.freqHz * time) +
            0.18 * sin(2 * pi * t.freqHz * 2 * time);
        final sample = (wave * env * 32767).round().clamp(-32768, 32767);
        samples.add(sample);
      }
    }
    return _encodeWav(samples, _sampleRate);
  }

  static Uint8List _encodeWav(List<int> pcmSamples, int sampleRate) {
    final dataSize = pcmSamples.length * 2;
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
    byteData.setUint32(16, 16, Endian.little); // PCM header size
    byteData.setUint16(20, 1, Endian.little); // PCM format
    byteData.setUint16(22, 1, Endian.little); // Mono
    byteData.setUint32(24, sampleRate, Endian.little);
    byteData.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
    byteData.setUint16(32, 2, Endian.little); // Block align
    byteData.setUint16(34, 16, Endian.little); // Bits per sample
    writeStr(36, 'data');
    byteData.setUint32(40, dataSize, Endian.little);

    var offset = 44;
    for (final s in pcmSamples) {
      byteData.setInt16(offset, s, Endian.little);
      offset += 2;
    }
    return byteData.buffer.asUint8List();
  }
}

class _Tone {
  final double freqHz;
  final double durationSec;
  final double volume;
  const _Tone(this.freqHz, this.durationSec, this.volume);
}
