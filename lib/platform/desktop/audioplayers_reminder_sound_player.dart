import 'package:audioplayers/audioplayers.dart';

import '../../services/app_log.dart';
import 'reminder_sound_player.dart';

/// Production player backed by `audioplayers`.
class AudioplayersReminderSoundPlayer implements ReminderSoundPlayer {
  AudioPlayer? _player;

  /// Gap between the two rings of an alarm cue.
  static const Duration ringGap = Duration(milliseconds: 700);

  @override
  Future<void> play(String assetPath, {int times = 1}) async {
    try {
      final existing = _player;
      final AudioPlayer player;
      if (existing == null) {
        player = AudioPlayer();
        _player = player;
        await player.setReleaseMode(ReleaseMode.stop);
      } else {
        player = existing;
      }
      final rounds = times < 1 ? 1 : times;
      for (int round = 0; round < rounds; round++) {
        if (round > 0) await Future<void>.delayed(ringGap);
        await player.play(AssetSource(assetPath), volume: 0.9);
      }
    } catch (e, st) {
      // A missing audio device must never swallow the reminder itself.
      logError('reminderSound', e, st);
    }
  }

  /// Releases the underlying native audio player.
  Future<void> dispose() async {
    final player = _player;
    _player = null;
    if (player == null) return;
    try {
      await player.dispose();
    } catch (_) {}
  }
}
