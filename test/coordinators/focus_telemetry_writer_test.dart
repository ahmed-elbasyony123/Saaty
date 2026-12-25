import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the timer writes onto a session row, and what it refuses to write
/// (#92).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late RecordingReminderGateway reminders;
  late AppSessionState state;
  late List<String> snacks;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    reminders = RecordingReminderGateway();
    state = AppSessionState();
    snacks = [];
    now = DateTime(2026, 12, 25, 9, 0);
  });

  TimerSessionController build({
    PlatformCapabilities capabilities = const PlatformCapabilities.windows(),
  }) {
    final hooks = SessionHooks(
      onChanged: () {},
      refreshWidgets: () async {},
      showSnack: snacks.add,
      showSnackBar: (_) {},
      scheduleCloudSync: () {},
      syncStreakRiskReminder: () async {},
      navigatorContext: () => null,
      updateSettings: (updated) async {
        state.settings = updated;
        await settingsStore.saveSettings(updated);
      },
      rescheduleReminders: () async {},
    );
    return TimerSessionController(
      clock: () => now,
      dependencies: AppDependencies.fake(
        capabilities: capabilities,
        data: data,
        settings: settingsStore,
        reminders: reminders,
      ),
      state: state,
      hooks: hooks,
    );
  }

  void advance(int seconds) => now = now.add(Duration(seconds: seconds));

  group('a completed session', () {
    test('carries the live signals, including a measured zero', () async {
      final timer = build();
      timer.start();
      advance(1500);
      await timer.completeCurrentPhase();

      final row = (await data.getAllPomodoroSessions()).single;
      expect(row.endedReason, PomodoroSession.reasonCompleted);
      expect(row.telemetrySource, PomodoroSession.sourceLive);
      expect(row.telemetryVersion, PomodoroSession.telemetryVersionCurrent);
      expect(row.pauseCount, 0);
      expect(row.totalPauseSec, 0);
      // No pause is not a pause at zero seconds.
      expect(row.timeToFirstPauseSec, isNull);
      expect(row.longestFocusSec, greaterThan(0));
      expect(row.localHour, 9);
      expect(row.dayOfWeek, DateTime(2026, 12, 25).weekday);
      expect(row.platform, 'windows');
      expect(row.sessionsTodayBefore, 0);
      expect(row.focusMinutesTodayBefore, 0);
      expect(row.utcOffsetMin, isNotNull);
      expect(row.energyRating, isNull, reason: 'no prompt exists yet');
      expect(row.breakSkipped, isNull, reason: 'no skip action exists yet');
      expect(row.suggestedMinutes, isNull, reason: 'nothing was proposed');
      expect(row.countsAsSession, isTrue);
    });

    test('counts the pauses the user took', () async {
      final timer = build();
      timer.start();
      advance(300);
      timer.pause();
      advance(120);
      timer.start();
      advance(600);
      await timer.completeCurrentPhase();

      final row = (await data.getAllPomodoroSessions()).single;
      expect(row.pauseCount, 1);
      expect(row.totalPauseSec, 120);
      expect(row.timeToFirstPauseSec, 300);
      // The row is stamped with the instant the session really began, not with
      // the paused time subtracted from the end.
      expect(
        DateTime.fromMillisecondsSinceEpoch(row.startedAt).hour,
        9,
      );
    });

    test('measures away on Android when the screen stays on', () async {
      final timer = build(
        capabilities: const PlatformCapabilities.android(),
      );
      timer.start();
      advance(60);
      await timer.handleAppPaused();
      advance(120);
      await timer.handleAppResumed();
      advance(1200);
      await timer.completeCurrentPhase();

      final row = (await data.getAllPomodoroSessions()).single;
      expect(row.awayCount, 1);
      expect(row.awaySec, 120);
      expect(row.platform, 'android');
    });

    test('keeps away null on desktop', () async {
      final timer = build();
      timer.start();
      advance(60);
      await timer.handleAppPaused();
      advance(120);
      await timer.handleAppResumed();
      advance(1200);
      await timer.completeCurrentPhase();

      final row = (await data.getAllPomodoroSessions()).single;
      // Desktop has no away: the user may be studying in another window.
      expect(row.awayCount, isNull);
      expect(row.awaySec, isNull);
      expect(row.platform, 'windows');
    });
  });

  group('a cancelled session', () {
    test('writes nothing under a minute', () async {
      final timer = build();
      timer.start();
      advance(59);
      timer.resetCurrentPhase();
      await Future<void>.delayed(Duration.zero);

      expect(await data.getAllPomodoroSessions(), isEmpty);
      expect(state.pomodorosToday, 0);
      expect(state.focusMinutesToday, 0);
    });

    test('writes a row at a minute that credits nothing', () async {
      final timer = build();
      timer.start();
      final planned = timer.plannedMinutes;
      advance(60);
      timer.resetCurrentPhase();
      await Future<void>.delayed(Duration.zero);

      final rows = await data.getAllPomodoroSessions();
      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.endedReason, PomodoroSession.reasonCancelled);
      expect(row.telemetrySource, PomodoroSession.sourceLive);
      expect(row.durationMinutes, 1);
      expect(row.plannedMinutes, planned);
      expect(row.xpEarned, 0);
      expect(row.countsAsSession, isFalse);
      // Nothing the user sees moves.
      expect(state.pomodorosToday, 0);
      expect(state.focusMinutesToday, 0);
      expect(state.settings.totalPomodoros, 0);
      expect(state.goals, isEmpty);
    });

    test('deleting one takes nothing back', () async {
      final timer = build();
      timer.start();
      advance(60);
      timer.resetCurrentPhase();
      await Future<void>.delayed(Duration.zero);
      final row = (await data.getAllPomodoroSessions()).single;

      // Give the day a real session first, so a wrong revert would show.
      await timer.recordPomodoroSession(durationMinutes: 25);
      final minutesAfterSession = state.focusMinutesToday;
      final pomosAfterSession = state.pomodorosToday;

      await timer.deletePomodoroSession(row);

      expect(state.focusMinutesToday, minutesAfterSession);
      expect(state.pomodorosToday, pomosAfterSession);
      expect(state.settings.totalPomodoros, 1);
      expect(await data.getAllPomodoroSessions(), hasLength(1));
    });
  });

  group('an abandoned session', () {
    test('is recorded as abandoned, not completed, with its real start',
        () async {
      // With overtime on, a session that ran past its end is not interrupted:
      // it resumes and keeps counting up. Abandonment is the other case, where
      // the phase was meant to end and the app was not there to see it.
      state.settings = state.settings.copyWith(overtimeEnabled: false);
      final timer = build();
      timer.start();
      final startedAtMs = now.millisecondsSinceEpoch;
      advance(300);
      // The tick is what credits focus minutes, and the snapshot carries what
      // was credited, so it has to run before the process "dies".
      await timer.handleAppResumed();
      // Snapshot the running session, then simulate the process dying: a new
      // controller restores the snapshot after the end time has gone by.
      await timer.handleAppPaused();
      advance(3600);

      final revived = build();
      await revived.restorePersistedSession();
      await Future<void>.delayed(Duration.zero);

      final rows = await data.getAllPomodoroSessions();
      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.endedReason, PomodoroSession.reasonAbandoned);
      expect(row.startedAt, startedAtMs);
      expect(row.countsAsSession, isFalse);
      expect(row.xpEarned, 0);
      expect(state.pomodorosToday, 0);
      expect(state.settings.totalPomodoros, 0);
    });
  });
}
