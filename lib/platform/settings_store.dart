import '../models/app_models.dart';

/// Persistence seam for settings and today's counters.
///
/// `SettingsService` (shared_preferences) is the production implementation;
/// [InMemorySettingsStore] backs tests.
abstract class SettingsStore {
  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
  Future<Map<String, int>> loadTodayStats();
  Future<void> saveTodayStats(int focusMinutes, int pomodoros);
  Future<void> resetLocalPrefs();
}

/// Pure-Dart [SettingsStore] for tests.
class InMemorySettingsStore implements SettingsStore {
  InMemorySettingsStore({AppSettings? initial}) : _settings = initial;

  AppSettings? _settings;
  int _focusMinutes = 0;
  int _pomodoros = 0;

  AppSettings get saved => _settings ?? AppSettings();

  @override
  Future<AppSettings> loadSettings() async => _settings ?? AppSettings();

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
  }

  @override
  Future<Map<String, int>> loadTodayStats() async => {
        'focusMinutes': _focusMinutes,
        'pomodoros': _pomodoros,
      };

  @override
  Future<void> saveTodayStats(int focusMinutes, int pomodoros) async {
    _focusMinutes = focusMinutes;
    _pomodoros = pomodoros;
  }

  @override
  Future<void> resetLocalPrefs() async {
    _settings = null;
    _focusMinutes = 0;
    _pomodoros = 0;
  }
}
