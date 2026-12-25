import '../../services/app_log.dart';
import '../../services/reminder_sound.dart';
import '../../services/reminder_toast_plan.dart';
import '../desktop_shell.dart';
import 'reminder_sound_player.dart';
import 'windows_toast_presenter.dart';

/// Decides how one reminder reaches the user on Windows, and what happens when
/// the toast cannot be shown.
///
/// Pure of any plugin: it talks to the [WindowsToastPresenter] seam, a
/// [ReminderSoundPlayer] and the [TrayService], so the whole routing - toast vs
/// tray/banner/chime, silent toast vs OS sound, single chime vs the alarm's
/// double ring - is unit tested without a Windows session.
class DesktopReminderPresenter {
  DesktopReminderPresenter({
    required WindowsToastPresenter toasts,
    ReminderSoundPlayer? soundPlayer,
    TrayService? tray,
    this.onInAppBanner,
  })  : _toasts = toasts,
        _sound = soundPlayer ?? NoopReminderSoundPlayer(),
        _tray = tray;

  final WindowsToastPresenter _toasts;
  final ReminderSoundPlayer _sound;
  TrayService? _tray;

  /// In-app banner the fallback shows when the window is visible.
  void Function(String title, String body)? onInAppBanner;

  /// Set once Windows has told us it will not deliver toasts to this process.
  /// Every later reminder goes straight to the fallback for the rest of the
  /// session instead of retrying a toast that cannot arrive.
  bool _toastsBlocked = false;

  bool get toastsBlocked => _toastsBlocked;

  void attachFallback({
    TrayService? tray,
    void Function(String title, String body)? onBanner,
  }) {
    _tray = tray ?? _tray;
    onInAppBanner = onBanner ?? onInAppBanner;
  }

  /// Marks toasts unusable, e.g. when the plugin could not be initialized.
  void markToastsBlocked() => _toastsBlocked = true;

  Future<void> present(ReminderToastPlan plan) async {
    if (_toastsBlocked) {
      await _fallback(plan);
      return;
    }
    bool shown;
    try {
      shown = await _toasts.present(plan);
    } catch (e, st) {
      logError('windowsToastPresent', e, st);
      // Transient failure: fall back for this reminder, keep trying next time.
      await _fallback(plan);
      return;
    }
    if (!shown) {
      // A refused toast is not going to start working mid-session, so this run
      // stops asking and leans on the fallback for every later reminder.
      _toastsBlocked = true;
      await _fallback(plan);
      return;
    }
    await _playSound(plan);
  }

  /// Tray flash, in-app banner and chime, each attempted independently so one
  /// failure still leaves the other two.
  Future<void> _fallback(ReminderToastPlan plan) async {
    final tray = _tray;
    if (tray != null && tray.isSupported) {
      try {
        await tray.notifyFallback(title: plan.title, body: plan.body);
      } catch (e, st) {
        logError('reminderTrayFallback', e, st);
      }
    }
    try {
      onInAppBanner?.call(plan.title, plan.body);
    } catch (e, st) {
      logError('reminderBannerFallback', e, st);
    }
    // The chime still rings when the toast could not: the reminder must not go
    // silent just because Windows refused to draw it.
    final asset = plan.soundAsset ?? reminderSoundAsset('saaty_bell');
    await _play(asset, plan.ringCount);
  }

  Future<void> _playSound(ReminderToastPlan plan) async {
    final asset = plan.soundAsset;
    if (asset == null) return;
    await _play(asset, plan.ringCount);
  }

  Future<void> _play(String? asset, int times) async {
    if (asset == null) return;
    try {
      await _sound.play(asset, times: times);
    } catch (e, st) {
      logError('reminderSoundPlay', e, st);
    }
  }
}
