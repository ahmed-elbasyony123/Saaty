import '../services/haptic_service.dart';
import '../services/sound_service.dart';

/// Haptics seam.
abstract class HapticsGateway {
  Future<void> load();
  Future<void> setEnabled(bool value);
  Future<void> success();
}

/// Sound-effects seam.
abstract class SoundGateway {
  Future<void> load();
  Future<void> setEnabled(bool value);
  void celebrate();
}

/// Production haptics backed by [HapticService].
class SystemHapticsGateway implements HapticsGateway {
  const SystemHapticsGateway();

  @override
  Future<void> load() => HapticService.instance.load();

  @override
  Future<void> setEnabled(bool value) => HapticService.instance.setEnabled(value);

  @override
  Future<void> success() => HapticService.success();
}

/// Production sounds backed by [SoundService].
class SystemSoundGateway implements SoundGateway {
  const SystemSoundGateway();

  @override
  Future<void> load() => SoundService.instance.load();

  @override
  Future<void> setEnabled(bool value) => SoundService.instance.setEnabled(value);

  @override
  void celebrate() => SoundService.celebrate();
}

/// Silent haptics for tests and platforms without a vibrator.
class NoopHapticsGateway implements HapticsGateway {
  int successCount = 0;

  @override
  Future<void> load() async {}

  @override
  Future<void> setEnabled(bool value) async {}

  @override
  Future<void> success() async {
    successCount++;
  }
}

/// Silent sounds for tests and platforms without audio.
class NoopSoundGateway implements SoundGateway {
  int celebrateCount = 0;

  @override
  Future<void> load() async {}

  @override
  Future<void> setEnabled(bool value) async {}

  @override
  void celebrate() {
    celebrateCount++;
  }
}
