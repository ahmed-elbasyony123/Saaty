/// Plays the reminder WAV assets on desktop.
///
/// Deliberately separate from `SoundService`/`SoundGateway`: reminder sounds
/// must stay audible when the user mutes the app's UI sound effects, which is
/// what the spec asks for ("independent of UI SFX mute toggle").
abstract class ReminderSoundPlayer {
  /// Plays [assetPath] (relative to `assets/`), [times] times in a row.
  Future<void> play(String assetPath, {int times = 1});
}

/// Silent player for tests and platforms without audio.
class NoopReminderSoundPlayer implements ReminderSoundPlayer {
  final List<({String asset, int times})> played = [];

  @override
  Future<void> play(String assetPath, {int times = 1}) async {
    played.add((asset: assetPath, times: times));
  }
}
