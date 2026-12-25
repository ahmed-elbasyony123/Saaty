import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/models/signal_coverage.dart';
import 'package:saaty_journal/platform/desktop/desktop_reminder_presenter.dart';
import 'package:saaty_journal/platform/desktop/windows_toast_presenter.dart';
import 'package:saaty_journal/screens/streaks_screen.dart';
import 'package:saaty_journal/services/arabic_quick_add_parser.dart';
import 'package:saaty_journal/services/health_coach_service.dart';
import 'package:saaty_journal/services/reminder_toast_plan.dart';
import 'package:saaty_journal/services/streak_service.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/saaty_cutscene_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ThrowingToastPresenter implements WindowsToastPresenter {
  int attempts = 0;

  @override
  Future<bool> initialize({
    required void Function(CheckinTarget target) onOpenCheckin,
    required void Function() onOpenRecap,
    required Future<void> Function(CheckinTarget target, String replyText)
    onInlineReply,
  }) async => true;

  @override
  Future<bool> present(ReminderToastPlan plan) async {
    attempts++;
    throw Exception('transient toast failure');
  }

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader('Cairo')
          ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf')))
        .load();
    // Drain the engine's async fontsChange system message before any widget
    // tree mounts RelayoutWhenSystemFontsChangeMixin listeners.
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('cancelled and abandoned Pomodoros earn zero total and weekly XP', () {
    final now = DateTime.now();
    final today = formatDateKey(now);
    final cancelled = PomodoroSession(
      id: 'p_cancel',
      date: today,
      startedAt: now.subtract(const Duration(minutes: 10)).millisecondsSinceEpoch,
      durationMinutes: 25,
      endedReason: PomodoroSession.reasonCancelled,
      xpEarned: 0,
    );
    final abandoned = PomodoroSession(
      id: 'p_abandon',
      date: today,
      startedAt: now.subtract(const Duration(minutes: 20)).millisecondsSinceEpoch,
      durationMinutes: 50,
      endedReason: PomodoroSession.reasonAbandoned,
      xpEarned: 0,
    );

    final base = StreakService.compute(
      entries: const [],
      goals: const [],
      totalPomodoros: 0,
      bonusXp: 0,
      streakFreezes: 0,
      pomodoroSessions: const [],
    );
    final withEnded = StreakService.compute(
      entries: const [],
      goals: const [],
      totalPomodoros: 0,
      bonusXp: 0,
      streakFreezes: 0,
      pomodoroSessions: [cancelled, abandoned],
    );

    expect(withEnded.totalXp, base.totalXp);
    expect(withEnded.weeklyXp, base.weeklyXp);
  });

  test('transient toast exception falls back without blocking future toasts',
      () async {
    final toasts = _ThrowingToastPresenter();
    final banners = <String>[];
    final presenter = DesktopReminderPresenter(
      toasts: toasts,
      onInAppBanner: (title, _) => banners.add(title),
    );
    final plan = ReminderToastPlan.adHoc(
      id: 1,
      title: 'تنبيه',
      body: 'رسالة',
      payload: 'test',
      soundKey: 'default',
    );

    await presenter.present(plan);
    expect(presenter.toastsBlocked, isFalse);
    expect(banners, hasLength(1));

    await presenter.present(plan);
    expect(toasts.attempts, 2);
    expect(banners, hasLength(2));
  });

  test('HealthCoachService handles moodless peak hours and null sleep logs',
      () {
    final now = DateTime(2026, 12, 25, 18);
    final entries = [
      JournalEntry(
        id: 'e1',
        date: '2026-12-23',
        hour: 10,
        text: 'مذاكرة',
        category: 'دراسة',
        mood: null,
      ),
      JournalEntry(
        id: 'e2',
        date: '2026-12-24',
        hour: 10,
        text: 'شغل',
        category: 'عمل',
        mood: null,
      ),
      JournalEntry(
        id: 'e3',
        date: '2026-12-25',
        hour: 10,
        text: 'مذاكرة',
        category: 'دراسة',
        mood: null,
      ),
    ];
    final healthLogs = [
      HealthLog(date: '2026-12-25', sleepHours: null, activityMinutes: 30, steps: 5000),
    ];
    final coverage = SignalCoverage.from(
      entries: entries,
      healthLogs: healthLogs,
      now: now,
    );

    expect(coverage.sleepDays, 0);
    expect(
      () => HealthCoachService.peakHourInsight(
        entries: entries,
        coverage: coverage,
      ),
      returnsNormally,
    );
    final sleepReply = HealthCoachService.answerLocally(
      question: 'النوم',
      entries: entries,
      goals: const [],
      healthLogs: healthLogs,
      now: now,
    );
    expect(sleepReply, isNot(contains('NaN')));
  });

  test('ArabicQuickAddParser rejects 24h hours combined with period words', () {
    final parsed = const ArabicQuickAddParser().parse(
      'اجتماع 14 الضهر',
      now: DateTime(2026, 12, 25, 9),
    );
    expect(parsed.time, isNot('26:00'));
  });

  test('runtime assets load cleanly from rootBundle after removing lottie',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const expectedAssets = [
      'assets/sounds/big_yahu.mp3',
      'assets/sounds/saaty_bell.wav',
      'assets/sounds/saaty_chime.wav',
      'assets/sounds/saaty_soft.wav',
      'assets/icon/tray_icon.ico',
      'assets/fonts/OFL.txt',
    ];
    for (final path in expectedAssets) {
      final data = await rootBundle.load(path);
      expect(data.lengthInBytes, greaterThan(0), reason: 'Empty asset: $path');
    }
  });

  testWidgets('StreaksScreen renders light and dark tabs without errors',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final summary = StreakService.compute(
      entries: const [],
      goals: const [],
      totalPomodoros: 0,
      bonusXp: 0,
      streakFreezes: 1,
      pomodoroSessions: const [],
    );

    for (final brightness in [Brightness.light, Brightness.dark]) {
      final palette =
          brightness == Brightness.light ? SaatyPalette.light : SaatyPalette.dark;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(brightness: brightness),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SaatyPaletteScope(
              palette: palette,
              metrics: SaatyMetrics.forWidth(1200),
              child: Scaffold(
                body: StreaksScreen(
                  summary: summary,
                  settings: AppSettings(darkMode: brightness == Brightness.dark),
                  totalLoggedHours: 5,
                  onClaimChestXp: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('الإنجازات'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('الدوري'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('SaatyCutsceneOverlay renders all 4 celebration cutscenes cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    for (final type in SaatyCutsceneType.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Cairo'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SaatyCutsceneOverlay(
                type: type,
                streakDays: 7,
                xpEarned: 50,
                durationMinutes: 25,
                nextPhaseLabel: 'راحة قصيرة',
                goalTitle: 'هدف تجريبي',
                goalTotalMinutes: 120,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(tester.takeException(), isNull, reason: 'Failed for $type');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });
}
