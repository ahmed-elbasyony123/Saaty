import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/streaks_screen.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/journal_goals_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../desktop_host.dart';

/// Regression test for #153: logging a manual journal hour earns XP but must
/// not change the displayed streak on `StreaksScreen`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('logging a manual hour leaves the displayed streak unchanged',
      (tester) async {
    final data = InMemoryAppDataStore();
    final settingsStore = InMemorySettingsStore();
    final state = AppSessionState();
    final hooks = SessionHooks(
      onChanged: () {},
      refreshWidgets: () async {},
      showSnack: (_) {},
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
    final journal = JournalGoalsController(
      dependencies: AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
      ),
      state: state,
      hooks: hooks,
    );

    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));
    await data.insertPomodoroSession(
      PomodoroSession(
        id: 'p_yesterday',
        date: formatDateKey(yesterday),
        startedAt: yesterday.millisecondsSinceEpoch,
        durationMinutes: 25,
        endedReason: PomodoroSession.reasonCompleted,
        isManual: false,
        xpEarned: 55,
      ),
    );
    state.pomodoroSessions = await data.getAllPomodoroSessions();
    state.settings = state.settings.copyWith(totalPomodoros: 1);

    Future<void> pumpStreaks() async {
      useDesktopWindow(tester);
      await tester.pumpWidget(
        desktopHost(
          StreaksScreen(
            summary: state.streakSummary,
            settings: state.settings,
            totalLoggedHours: state.entries.length,
            onClaimChestXp: (_) {},
          ),
        ),
      );
      await tester.pump();
    }

    await pumpStreaks();
    expect(find.text('1 أيام متتالية'), findsOneWidget);
    expect(find.text('أطول سلسلة: 1 أيام • 55 XP ⚡'), findsOneWidget);

    await journal.saveEntry(
      JournalEntry(
        id: 'manual_today',
        date: formatDateKey(today),
        hour: 11,
        text: 'ساعة يدوية',
        category: 'عمل',
        mood: '🔥',
      ),
      celebrateIfFirstToday: false,
    );

    await pumpStreaks();
    expect(find.text('1 أيام متتالية'), findsOneWidget);
    expect(find.text('2 أيام متتالية'), findsNothing);
    expect(find.text('أطول سلسلة: 1 أيام • 70 XP ⚡'), findsOneWidget);
  });
}
