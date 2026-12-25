import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/daily_quest_service.dart';
import 'package:saaty_journal/services/streak_service.dart';

JournalEntry _entry(String id, DateTime day, {int hour = 9}) => JournalEntry(
      id: id,
      date: formatDateKey(day),
      hour: hour,
      text: 'عمل',
      category: 'عمل',
      mood: '🔥',
    );

void main() {
  final today = DateTime.now();

  group('StreakService.compute', () {
    test('counts consecutive days that end today', () {
      final entries = [
        _entry('a', today),
        _entry('b', today.subtract(const Duration(days: 1))),
        _entry('c', today.subtract(const Duration(days: 2))),
      ];
      final s = StreakService.compute(
        entries: entries,
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
      );
      expect(s.currentStreak, 3);
      expect(s.longestStreak, 3);
    });

    test('yesterday still counts while today is empty', () {
      final entries = [
        _entry('a', today.subtract(const Duration(days: 1))),
        _entry('b', today.subtract(const Duration(days: 2))),
      ];
      final s = StreakService.compute(
        entries: entries,
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
      );
      expect(s.currentStreak, 2);
    });

    test('a missed day resets the current streak', () {
      final entries = [
        _entry('a', today),
        _entry('b', today.subtract(const Duration(days: 3))),
      ];
      final s = StreakService.compute(
        entries: entries,
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
      );
      expect(s.currentStreak, 1);
      expect(s.longestStreak, 1);
    });

    test('old run stays as longest streak after a break', () {
      final entries = [
        _entry('a', today.subtract(const Duration(days: 2))),
        _entry('b', today.subtract(const Duration(days: 3))),
      ];
      final s = StreakService.compute(
        entries: entries,
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
      );
      expect(s.currentStreak, 0);
      expect(s.longestStreak, 2);
    });

    test('XP adds entries, pomodoros, milestones and bonus', () {
      final goal = Goal(
        id: 'g1',
        title: 'هدف',
        category: 'عمل',
        targetHours: 10,
        milestones: [
          GoalMilestone(id: 'm1', goalId: 'g1', text: 'خطوة', done: true),
          GoalMilestone(id: 'm2', goalId: 'g1', text: 'خطوة', done: false),
        ],
      );
      final s = StreakService.compute(
        entries: [_entry('a', today), _entry('b', today)],
        goals: [goal],
        totalPomodoros: 2,
        bonusXp: 10,
      );
      // 2*15 + 2*25 + 1*50 + 10 = 140
      expect(s.totalXp, 140);
    });

    test('last 7 days has 7 slots and today is the last one', () {
      final s = StreakService.compute(
        entries: [_entry('a', today)],
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
      );
      expect(s.last7DaysCompleted.length, 7);
      expect(s.last7DaysLabels.length, 7);
      expect(s.last7DaysCompleted.last, isTrue);
    });

    test('league rises with XP across the twelve-tier ladder', () {
      StreakSummary at(int xp) => StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 0,
        bonusXp: xp,
      );

      expect(at(0).leagueName, 'الدوري البرونزي');
      expect(at(700).leagueName, 'الدوري الذهبي');
      expect(at(13000).leagueName, 'الدوري الماسي');
      expect(at(13000).nextLeagueName, 'الدوري الأسطوري');
      expect(at(25000).leagueName, 'دوري النخبة');
      expect(at(25000).level, greaterThan(10));

      final top = at(85000);
      expect(top.leagueName, 'دوري ساعو الأعظم');
      expect(top.nextLeagueName, isNull);
      expect(top.xpToNextLeague, 0);
    });

    test('duration-scaled pomodoro XP rewards longer sessions and hard mode', () {
      final xp15 = StreakService.calculatePomodoroXp(durationMinutes: 15);
      final xp25 = StreakService.calculatePomodoroXp(durationMinutes: 25);
      final xp60 = StreakService.calculatePomodoroXp(durationMinutes: 60);
      final xp60Hard = StreakService.calculatePomodoroXp(
        durationMinutes: 60,
        hardMode: true,
      );
      expect(xp25, greaterThan(xp15));
      expect(xp60, greaterThan(xp25));
      expect(xp60Hard, greaterThan(xp60));
    });

    test('pomodoro sessions keep daily streak alive and add weekly XP', () {
      final s = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [
          PomodoroSession(
            id: 'p1',
            date: formatDateKey(today),
            startedAt: today.millisecondsSinceEpoch,
            durationMinutes: 45,
            xpEarned: 110,
          ),
        ],
      );
      expect(s.currentStreak, 1);
      expect(s.totalXp, 110);
      expect(s.weeklyXp, 110);
    });

    test('weekly XP counts only entries since Monday', () {
      final monday = today.subtract(Duration(days: today.weekday - 1));
      final entries = [
        _entry('a', monday),
        _entry('b', today),
        _entry('c', monday.subtract(const Duration(days: 1))),
      ];
      final s = StreakService.compute(
        entries: entries,
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
      );
      expect(s.weeklyXp, 30);
    });

    test('total XP is stable across days because pomodoros are lifetime', () {
      final s = StreakService.compute(
        entries: [_entry('a', today)],
        goals: [],
        totalPomodoros: 4,
        bonusXp: 0,
      );
      // 15 + 4*25 = 115
      expect(s.totalXp, 115);
    });

    test('a streak freeze bridges one missed day', () {
      final entries = [
        _entry('a', today),
        _entry('b', today.subtract(const Duration(days: 2))),
        _entry('c', today.subtract(const Duration(days: 3))),
      ];
      final withoutFreeze = StreakService.compute(
        entries: entries,
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
      );
      expect(withoutFreeze.currentStreak, 1);
      expect(withoutFreeze.freezesUsed, 0);

      final withFreeze = StreakService.compute(
        entries: entries,
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
        streakFreezes: 1,
      );
      expect(withFreeze.currentStreak, 3);
      expect(withFreeze.freezesUsed, 1);
    });

    test('two missed days need two freezes', () {
      final entries = [
        _entry('a', today),
        _entry('b', today.subtract(const Duration(days: 3))),
      ];
      final s = StreakService.compute(
        entries: entries,
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
        streakFreezes: 1,
      );
      expect(s.currentStreak, 1);
      expect(s.freezesUsed, 1);
    });

    test('freeze does not count days before the first entry', () {
      final s = StreakService.compute(
        entries: [_entry('a', today)],
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
        streakFreezes: 3,
      );
      expect(s.currentStreak, 1);
      expect(s.freezesUsed, 0);
    });

    test('offline leaderboard has only the current user', () {
      final list = StreakService.buildWeeklyLeaderboard(
        userName: 'أحمد',
        userXp: 45,
        userStreak: 2,
      );
      expect(list.length, 1);
      expect(list.first.isCurrentUser, isTrue);
      expect(list.first.name, 'أحمد');
    });
  
    test('manual pomodoro sessions award 0 XP', () {
      final manual = PomodoroSession(
        id: 'pm_manual',
        date: formatDateKey(today),
        startedAt: today.millisecondsSinceEpoch,
        durationMinutes: 50,
        isManual: true,
        xpEarned: 60, // even if nonzero stored, StreakService must ignore manual
      );
      final live = PomodoroSession(
        id: 'pm_live',
        date: formatDateKey(today),
        startedAt: today.millisecondsSinceEpoch,
        durationMinutes: 25,
        isManual: false,
        xpEarned: 30,
      );
      final sManualOnly = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
        pomodoroSessions: [manual],
      );
      expect(sManualOnly.totalXp, 0);

      final sWithLive = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 0,
        bonusXp: 0,
        pomodoroSessions: [manual, live],
      );
      expect(sWithLive.totalXp, 30);
    });
  });

  group('DailyQuestService', () {
    test('generates 3 unique realistic quests and does not repeat yesterday', () {
      final d1 = DateTime(2026, 5, 10);
      final d2 = DateTime(2026, 5, 11);
      final q1 = DailyQuestService.buildTodayQuests(
        now: d1,
        entries: [],
        pomodoroSessions: [],
        claimedIds: {},
      );
      final q2 = DailyQuestService.buildTodayQuests(
        now: d2,
        entries: [],
        pomodoroSessions: [],
        claimedIds: {},
      );
      expect(q1.length, 3);
      expect(q2.length, 3);
      expect(q1.map((q) => q.id).toSet().length, 3);
      expect(q2.map((q) => q.id).toSet().length, 3);
      final overlap = q1.map((q) => q.id).toSet().intersection(
            q2.map((q) => q.id).toSet(),
          );
      expect(overlap, isEmpty);
    });

    test('wide checkin interval (e.g. 7h) never generates journal_3 or journal_4', () {
      for (int day = 1; day <= 30; day++) {
        final quests = DailyQuestService.buildTodayQuests(
          now: DateTime(2026, 6, day),
          entries: [],
          pomodoroSessions: [],
          claimedIds: {},
          startHour: 8,
          endHour: 22,
          checkinIntervalHours: 7,
        );
        for (final q in quests) {
          if (q.category == QuestCategory.journal) {
            expect(q.target, lessThanOrEqualTo(1));
          }
        }
      }
    });
  });

  group('habits (#103)', () {
    HabitCheckin tick(String habitId, String date) =>
        HabitCheckin.forDay(habitId: habitId, date: date);

    StreakSummary summaryWith({
      List<JournalEntry> entries = const [],
      List<HabitCheckin> habits = const [],
      List<PomodoroSession> sessions = const [],
    }) =>
        StreakService.compute(
          entries: entries,
          goals: const [],
          totalPomodoros: 0,
          bonusXp: 0,
          pomodoroSessions: sessions,
          habitCheckins: habits,
        );

    test('a day with only a habit check-in keeps the streak', () {
      final today = formatDateKey(DateTime.now());
      final yesterday = formatDateKey(
        DateTime.now().subtract(const Duration(days: 1)),
      );

      final summary = summaryWith(
        habits: [tick('h1', yesterday), tick('h1', today)],
      );

      expect(summary.currentStreak, 2);
      expect(summary.last7DaysCompleted.last, isTrue);
    });

    test('a habit-only week reads the same as an entry-only week', () {
      final entryWeek = <JournalEntry>[];
      final habitWeek = <HabitCheckin>[];
      for (var i = 0; i < 7; i++) {
        final key = formatDateKey(
          DateTime.now().subtract(Duration(days: i)),
        );
        entryWeek.add(
          JournalEntry(
            id: 'e$i',
            date: key,
            hour: 9,
            text: 'شغل',
            category: 'عمل',
            mood: '😊',
          ),
        );
        habitWeek.add(tick('h1', key));
      }

      final byEntries = summaryWith(entries: entryWeek);
      final byHabits = summaryWith(habits: habitWeek);

      expect(byHabits.last7DaysCompleted, byEntries.last7DaysCompleted);
      expect(byHabits.currentStreak, byEntries.currentStreak);
    });

    test('a habit on a day that already has an entry does not double the day',
        () {
      final today = formatDateKey(DateTime.now());
      final withEntryOnly = summaryWith(
        entries: [
          JournalEntry(
            id: 'e1',
            date: today,
            hour: 9,
            text: 'شغل',
            category: 'عمل',
            mood: '😊',
          ),
        ],
      );
      final withBoth = summaryWith(
        entries: [
          JournalEntry(
            id: 'e1',
            date: today,
            hour: 9,
            text: 'شغل',
            category: 'عمل',
            mood: '😊',
          ),
        ],
        habits: [tick('h1', today)],
      );

      expect(withBoth.currentStreak, withEntryOnly.currentStreak);
      expect(withBoth.last7DaysCompleted, withEntryOnly.last7DaysCompleted);
      // The day is one day; the XP is one award per source.
      expect(withBoth.totalXp, withEntryOnly.totalXp + StreakService.habitCheckinXp);
    });

    test('XP is one award per habit per day, read from the rows', () {
      final today = formatDateKey(DateTime.now());
      final yesterday = formatDateKey(
        DateTime.now().subtract(const Duration(days: 1)),
      );

      final summary = summaryWith(
        habits: [
          tick('h1', yesterday),
          tick('h1', today),
          tick('h2', today),
        ],
      );

      expect(summary.totalXp, 3 * StreakService.habitCheckinXp);
    });

    test('an un-ticked day is a tombstone and earns nothing', () {
      final today = formatDateKey(DateTime.now());
      final summary = summaryWith(
        habits: [tick('h1', today).copyWith(deletedAt: 1)],
      );

      expect(summary.totalXp, 0);
      expect(summary.currentStreak, 0);
    });

    test('a missed habit does not break the streak', () {
      final today = formatDateKey(DateTime.now());
      final yesterday = formatDateKey(
        DateTime.now().subtract(const Duration(days: 1)),
      );

      // Ticked yesterday, missed today, but today has an entry.
      final summary = summaryWith(
        habits: [tick('h1', yesterday)],
        entries: [
          JournalEntry(
            id: 'e1',
            date: today,
            hour: 9,
            text: 'شغل',
            category: 'عمل',
            mood: '😊',
          ),
        ],
      );

      expect(summary.currentStreak, 2);
    });

    test('the first-activity guard sees entries, sessions and habits', () {
      final day = '2026-12-25';
      expect(
        StreakService.hasActivityOn(dateKey: day, entries: const []),
        isFalse,
      );
      expect(
        StreakService.hasActivityOn(
          dateKey: day,
          entries: const [],
          habitCheckins: [tick('h1', day)],
        ),
        isTrue,
      );
      expect(
        StreakService.hasActivityOn(
          dateKey: day,
          entries: const [],
          pomodoroSessions: [
            PomodoroSession(
              id: 'p1',
              date: day,
              startedAt: 0,
              durationMinutes: 50,
              taskText: 'شغل',
            ),
          ],
        ),
        isTrue,
      );
      expect(
        StreakService.hasActivityOn(
          dateKey: day,
          entries: const [],
          habitCheckins: [tick('h1', day).copyWith(deletedAt: 1)],
        ),
        isFalse,
      );
    });
  });
}
