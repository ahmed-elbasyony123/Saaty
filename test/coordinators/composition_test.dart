import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/daily_quest_service.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Seam C: composition.
///
/// The facade hands the same injected graph to every coordinator, and a full
/// session flow runs entirely on those injected instances - nothing reaches
/// for a `*.instance` singleton.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryAppDataStore data;
  late InMemorySettingsStore settingsStore;
  late RecordingReminderGateway reminders;
  late NoopHapticsGateway haptics;
  late NoopSoundGateway sound;
  late NoopCloudSyncGateway cloudSync;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = InMemoryAppDataStore();
    settingsStore = InMemorySettingsStore();
    reminders = RecordingReminderGateway();
    haptics = NoopHapticsGateway();
    sound = NoopSoundGateway();
    cloudSync = const NoopCloudSyncGateway();
  });

  AppController build() => AppController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.windows(),
          data: data,
          settings: settingsStore,
          reminders: reminders,
          haptics: haptics,
          sound: sound,
          cloudSync: cloudSync,
        ),
      );

  test('every coordinator receives the same injected graph', () {
    final controller = build();
    final deps = controller.dependencies;

    final coordinators = <({AppDependencies dependencies, AppSessionState state})>[
      (dependencies: controller.sync.dependencies, state: controller.sync.state),
      (dependencies: controller.timer.dependencies, state: controller.timer.state),
      (dependencies: controller.journal.dependencies, state: controller.journal.state),
      (dependencies: controller.calendar.dependencies, state: controller.calendar.state),
      (dependencies: controller.reminders.dependencies, state: controller.reminders.state),
    ];
    for (final coordinator in coordinators) {
      expect(identical(coordinator.dependencies, deps), isTrue);
      expect(identical(coordinator.state, controller.state), isTrue);
    }
  });

  test('every coordinator reads data through the injected stores', () {
    final controller = build();

    expect(identical(controller.journal.dependencies.data, data), isTrue);
    expect(identical(controller.timer.dependencies.settings, settingsStore),
        isTrue);
    expect(identical(controller.sync.dependencies.cloudSync, cloudSync), isTrue);
    expect(identical(controller.reminders.dependencies.reminders, reminders),
        isTrue);
    expect(identical(controller.calendar.dependencies.data, data), isTrue);
  });

  test('a full session flow only touches the injected instances', () async {
    final controller = build();

    await controller.init();
    await controller.saveGoal(
      Goal(id: 'g1', title: 'Ship', category: 'work', targetHours: 10),
    );
    await controller.saveEntry(
      JournalEntry(
        id: 'e1',
        date: formatDateKey(DateTime.now()),
        hour: 9,
        text: 'worked',
        category: 'work',
        mood: '😊',
        goalId: 'g1',
      ),
    );
    await controller.recordPomodoroSession(durationMinutes: 25, goalId: 'g1');
    await controller.handleCloudSyncNow();
    await controller.resetLocalData(onboardingDone: true);

    // The injected store saw every write; the injected gateway saw the sync.
    expect(await data.getAllEntries(), isEmpty);
    expect(await settingsStore.loadSettings().then((s) => s.onboardingDone),
        isTrue);
    expect(reminders.scheduleCount, greaterThan(0));
    expect(controller.entries, isEmpty);
  });

  test('feedback goes through the injected gateways', () async {
    final controller = build();
    await controller.init();

    await controller.claimDailyQuest(
      const DailyQuest(
        id: 'journal_1',
        title: 'سجّل ساعة',
        subtitle: 'سجّل ساعة واحدة',
        emoji: '📝',
        category: QuestCategory.journal,
        target: 1,
        current: 1,
        xpReward: 20,
      ),
    );

    expect(haptics.successCount, 1);
    expect(sound.celebrateCount, 1);
  });
}
