import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The startup split: what the first frame waits for, what lands behind it, and
/// the side effects of moving the rest off the critical path.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemorySettingsStore settingsStore;
  late RecordingReminderGateway reminders;
  late _RecordingHaptics haptics;
  late _RecordingSound sound;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    settingsStore = InMemorySettingsStore();
    reminders = RecordingReminderGateway();
    haptics = _RecordingHaptics();
    sound = _RecordingSound();
  });

  AppController build(AppDataStore data) => AppController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.windows(),
          data: data,
          settings: settingsStore,
          reminders: reminders,
          haptics: haptics,
          sound: sound,
        ),
      );

  String today() => formatDateKey(DateTime.now());

  String daysAgo(int days) =>
      formatDateKey(DateTime.now().subtract(Duration(days: days)));

  JournalEntry entry({String id = 'e1', int hour = 9, String? date}) =>
      JournalEntry(
        id: id,
        date: date ?? today(),
        hour: hour,
        text: 'worked',
        category: 'work',
        mood: '😊',
      );

  group('first frame', () {
    test('init(awaitContent: false) clears loading before the rows arrive',
        () async {
      await settingsStore.saveSettings(AppSettings(displayName: 'Ahmed'));
      final data = _GatedDataStore();
      await data.upsertEntry(entry());
      final c = build(data);
      addTearDown(c.dispose);

      await c.init(awaitContent: false);

      expect(c.loading, isFalse);
      expect(c.contentLoaded, isFalse);
      expect(c.entries, isEmpty);
      expect(c.settings.displayName, 'Ahmed');

      data.release.complete();
      await c.contentSettled;

      expect(c.contentLoaded, isTrue);
      expect(c.entries, hasLength(1));
    });

    test('the lock destination is decided before the rows load', () async {
      await settingsStore.saveSettings(
        AppSettings(appLockEnabled: true, pinHash: 'hash'),
      );
      final data = _GatedDataStore();
      final c = build(data);
      addTearDown(c.dispose);

      await c.init(awaitContent: false);

      expect(c.lockActive, isTrue);
      expect(c.unlocked, isFalse);
      expect(c.contentLoaded, isFalse);

      data.release.complete();
      await c.contentSettled;

      expect(c.unlocked, isFalse);
    });

    test('listeners see the shell before the rows', () async {
      final data = _GatedDataStore();
      final c = build(data);
      addTearDown(c.dispose);
      var sawShellWithoutRows = false;
      c.addListener(() {
        if (!c.loading && !c.contentLoaded) sawShellWithoutRows = true;
      });

      await c.init(awaitContent: false);

      expect(sawShellWithoutRows, isTrue);

      data.release.complete();
      await c.contentSettled;
    });

    test('init() still resolves with the rows loaded', () async {
      final data = InMemoryAppDataStore();
      await data.upsertEntry(entry());
      final c = build(data);
      addTearDown(c.dispose);

      await c.init();

      expect(c.loading, isFalse);
      expect(c.contentLoaded, isTrue);
      expect(c.entries, hasLength(1));
    });
  });

  group('behind the shell', () {
    test('the rows land and the saved switches are applied', () async {
      await settingsStore.saveSettings(
        AppSettings(hapticsEnabled: false, soundsEnabled: false),
      );
      final data = InMemoryAppDataStore();
      await data.upsertEntry(entry());
      await data.upsertGoal(
        Goal(id: 'g1', title: 'Ship Saaty', category: 'work', targetHours: 10),
      );
      final c = build(data);
      addTearDown(c.dispose);

      await c.init(awaitContent: false);
      await c.contentSettled;

      expect(c.contentLoaded, isTrue);
      expect(c.entries, hasLength(1));
      expect(c.goals, hasLength(1));
      expect(c.currentGoalId, 'g1');
      expect(haptics.enabled, isFalse);
      expect(sound.enabled, isFalse);
    });

    test('streak freezes are spent once, and only after the rows are in',
        () async {
      await settingsStore.saveSettings(AppSettings(streakFreezes: 3));
      final data = InMemoryAppDataStore();
      // Today and three days ago: the two days between them are what the
      // freezes cover. Streaks only count completed non-manual sessions (#153).
      final today = DateTime.now();
      final threeDaysAgo = today.subtract(const Duration(days: 3));
      await data.insertPomodoroSession(
        PomodoroSession(
          id: 'p1',
          date: formatDateKey(today),
          startedAt: today.millisecondsSinceEpoch,
          durationMinutes: 25,
          endedReason: PomodoroSession.reasonCompleted,
          xpEarned: 55,
        ),
      );
      await data.insertPomodoroSession(
        PomodoroSession(
          id: 'p2',
          date: daysAgo(3),
          startedAt: threeDaysAgo.millisecondsSinceEpoch,
          durationMinutes: 25,
          endedReason: PomodoroSession.reasonCompleted,
          xpEarned: 55,
        ),
      );
      final c = build(data);
      addTearDown(c.dispose);

      await c.init(awaitContent: false);
      await c.contentSettled;

      // Three freezes minus the two days they cover. Spending them twice, or
      // against a half-loaded session, would leave none.
      expect(c.settings.streakFreezes, 1);
      expect(settingsStore.saved.streakFreezes, 1);
    });

    test('a save made while the rows load is not overwritten', () async {
      final data = _GatedDataStore();
      await data.upsertEntry(entry(id: 'e1'));
      final c = build(data);
      addTearDown(c.dispose);

      await c.init(awaitContent: false);
      // The bootstrap is holding a snapshot taken before this save.
      await c.saveEntry(entry(id: 'e2', hour: 10));
      expect(c.entries, hasLength(2));

      data.release.complete();
      await c.contentSettled;

      expect(c.entries, hasLength(2));
    });

    test('a failing store still ends the loading state', () async {
      final c = build(_ThrowingDataStore());
      addTearDown(c.dispose);

      await c.init(awaitContent: false);
      await c.contentSettled;

      expect(c.loading, isFalse);
      expect(c.contentLoaded, isTrue);
    });
  });
}

/// Holds the first entry read open, and hands back the rows as they were before
/// the gate opened - the way a slow query returns an older snapshot.
class _GatedDataStore extends InMemoryAppDataStore {
  final Completer<void> release = Completer<void>();
  bool _held = false;

  @override
  Future<List<JournalEntry>> getAllEntries() async {
    if (_held) return super.getAllEntries();
    _held = true;
    final snapshot = await super.getAllEntries();
    await release.future;
    return snapshot;
  }
}

class _ThrowingDataStore extends InMemoryAppDataStore {
  @override
  Future<List<JournalEntry>> getAllEntries() async =>
      throw StateError('database unavailable');
}

class _RecordingHaptics implements HapticsGateway {
  bool? enabled;

  @override
  Future<void> load() async {}

  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }

  @override
  Future<void> success() async {}
}

class _RecordingSound implements SoundGateway {
  bool? enabled;

  @override
  Future<void> load() async {}

  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }

  @override
  void celebrate() {}
}
