import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/desktop/desktop_reminder_presenter.dart';
import 'package:saaty_journal/platform/desktop/reminder_sound_player.dart';
import 'package:saaty_journal/platform/desktop/windows_toast_presenter.dart';
import 'package:saaty_journal/platform/desktop_shell.dart';
import 'package:saaty_journal/services/reminder_scheduler.dart';
import 'package:saaty_journal/services/reminder_toast_plan.dart';

class _FakeToasts implements WindowsToastPresenter {
  final List<ReminderToastPlan> presented = [];
  bool available = true;
  bool throwOnPresent = false;
  int initializeCount = 0;

  @override
  Future<bool> initialize({
    required void Function(CheckinTarget target) onOpenCheckin,
    required void Function() onOpenRecap,
    required Future<void> Function(CheckinTarget target, String replyText)
    onInlineReply,
  }) async {
    initializeCount++;
    return available;
  }

  @override
  Future<bool> present(ReminderToastPlan plan) async {
    if (throwOnPresent) throw StateError('toast exploded');
    presented.add(plan);
    return available;
  }

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

class _FakeTray implements TrayService {
  int fallbacks = 0;
  String? lastTitle;
  String? lastBody;

  @override
  bool get isSupported => true;

  @override
  Future<void> initialize({
    required void Function() onOpenApp,
    required void Function() onTogglePomodoro,
    required void Function() onQuickCheckin,
    required void Function() onToggleMiniMode,
    required void Function() onLockNow,
    required void Function() onQuit,
  }) async {}

  @override
  Future<void> updateTooltip(String tooltip) async {}

  @override
  Future<void> updateState({
    required bool timerRunning,
    required bool lockEnabled,
    required bool inMiniMode,
  }) async {}

  @override
  Future<void> notifyFallback({required String title, required String body}) async {
    fallbacks++;
    lastTitle = title;
    lastBody = body;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  late _FakeToasts toasts;
  late _FakeTray tray;
  late NoopReminderSoundPlayer sound;
  late List<String> banners;

  ReminderToastPlan plan({String soundKey = 'saaty_bell', bool alarm = true}) =>
      buildReminderToastPlan(
        fire: ReminderFire(
          kind: ReminderKind.hourlyCheckin,
          slotStart: DateTime(2026, 12, 25, 9),
          slotKey: 'hourly:2026-12-25T09',
          hour: 9,
        ),
        settings: AppSettings(
          notificationSoundKey: soundKey,
          reminderMode: alarm ? ReminderMode.alarm : ReminderMode.notification,
        ),
        title: 'عنوان',
        body: 'نص',
      );

  DesktopReminderPresenter build() => DesktopReminderPresenter(
        toasts: toasts,
        soundPlayer: sound,
        tray: tray,
        onInAppBanner: (title, body) => banners.add('$title|$body'),
      );

  setUp(() {
    toasts = _FakeToasts();
    tray = _FakeTray();
    sound = NoopReminderSoundPlayer();
    banners = [];
  });

  test('a delivered toast plays the custom sound twice for an alarm', () async {
    await build().present(plan());

    expect(toasts.presented, hasLength(1));
    expect(sound.played, hasLength(1));
    expect(sound.played.single.asset, 'sounds/saaty_bell.wav');
    expect(sound.played.single.times, 2);
    expect(tray.fallbacks, 0);
    expect(banners, isEmpty);
  });

  test('the default sound leaves playback to Windows', () async {
    await build().present(plan(soundKey: 'default'));

    expect(toasts.presented, hasLength(1));
    expect(sound.played, isEmpty);
  });

  test('a notification-mode reminder rings once', () async {
    await build().present(plan(alarm: false));

    expect(sound.played.single.times, 1);
  });

  test('a refused toast falls back to tray, banner and chime', () async {
    toasts.available = false;
    final presenter = build();

    await presenter.present(plan());

    expect(tray.fallbacks, 1);
    expect(tray.lastTitle, 'عنوان');
    expect(tray.lastBody, 'نص');
    expect(banners, hasLength(1));
    expect(sound.played, hasLength(1));
    expect(presenter.toastsBlocked, isTrue);
  });

  test('once blocked it stops asking for toasts', () async {
    toasts.available = false;
    final presenter = build();
    await presenter.present(plan());
    final attempts = toasts.presented.length;

    await presenter.present(plan());

    expect(toasts.presented.length, attempts);
    expect(tray.fallbacks, 2);
  });

  test('a throwing toast falls back without blocking future toasts', () async {
    toasts.throwOnPresent = true;
    final presenter = build();

    await presenter.present(plan());

    expect(tray.fallbacks, 1);
    expect(banners, hasLength(1));
    expect(presenter.toastsBlocked, isFalse);
  });

  test('an unregistered plugin blocks toasts before the first reminder', () async {
    final presenter = build();
    presenter.markToastsBlocked();

    await presenter.present(plan());

    expect(toasts.presented, isEmpty);
    expect(tray.fallbacks, 1);
  });

  test('a tray that is unavailable still leaves the banner and chime', () async {
    toasts.available = false;
    final presenter = DesktopReminderPresenter(
      toasts: toasts,
      soundPlayer: sound,
      onInAppBanner: (title, body) => banners.add(title),
    );

    await presenter.present(plan());

    expect(banners, hasLength(1));
    expect(sound.played, hasLength(1));
  });
}
