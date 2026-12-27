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

PomodoroSession _session(
  String id,
  DateTime day, {
  int durationMinutes = 25,
  bool isManual = false,
  String? endedReason = PomodoroSession.reasonCompleted,
  int xpEarned = 55,
}) =>
    PomodoroSession(
      id: id,
      date: formatDateKey(day),
      startedAt: day.millisecondsSinceEpoch,
      durationMinutes: durationMinutes,
      isManual: isManual,
      endedReason: endedReason,
      xpEarned: xpEarned,
    );

void main() {
  final today = DateTime.now();

  group('StreakService.compute', () {
    test('counts consecutive days that end today', () {
      final sessions = [
        _session('a', today),
        _session('b', today.subtract(const Duration(days: 1))),
        _session('c', today.subtract(const Duration(days: 2))),
      ];
      final s = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 3,
        bonusXp: 0,
        pomodoroSessions: sessions,
      );
      expect(s.currentStreak, 3);
      expect(s.longestStreak, 3);
    });

    test('yesterday still counts while today is empty', () {
      final sessions = [
        _session('a', today.subtract(const Duration(days: 1))),
        _session('b', today.subtract(const Duration(days: 2))),
      ];
      final s = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 2,
        bonusXp: 0,
        pomodoroSessions: sessions,
      );
      expect(s.currentStreak, 2);
    });

    test('a missed day resets the current streak', () {
      final sessions = [
        _session('a', today),
        _session('b', today.subtract(const Duration(days: 3))),
      ];
      final s = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 2,
        bonusXp: 0,
        pomodoroSessions: sessions,
      );
      expect(s.currentStreak, 1);
      expect(s.longestStreak, 1);
    });

    test('old run stays as longest streak after a break', () {
      final sessions = [
        _session('a', today.subtract(const Duration(days: 2))),
        _session('b', today.subtract(const Duration(days: 3))),
      ];
      final s = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 2,
        bonusXp: 0,
        pomodoroSessions: sessions,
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
        entries: [],
        goals: [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [_session('a', today)],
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
      final sessions = [
        _session('a', today),
        _session('b', today.subtract(const Duration(days: 2))),
        _session('c', today.subtract(const Duration(days: 3))),
      ];
      final withoutFreeze = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 3,
        bonusXp: 0,
        pomodoroSessions: sessions,
      );
      expect(withoutFreeze.currentStreak, 1);
      expect(withoutFreeze.freezesUsed, 0);

      final withFreeze = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 3,
        bonusXp: 0,
        streakFreezes: 1,
        pomodoroSessions: sessions,
      );
      expect(withFreeze.currentStreak, 3);
      expect(withFreeze.freezesUsed, 1);
    });

    test('two missed days need two freezes', () {
      final sessions = [
        _session('a', today),
        _session('b', today.subtract(const Duration(days: 3))),
      ];
      final s = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 2,
        bonusXp: 0,
        streakFreezes: 1,
        pomodoroSessions: sessions,
      );
      expect(s.currentStreak, 1);
      expect(s.freezesUsed, 1);
    });

    test('freeze does not count days before the first completed session', () {
      final s = StreakService.compute(
        entries: [],
        goals: [],
        totalPomodoros: 1,
        bonusXp: 0,
        streakFreezes: 3,
        pomodoroSessions: [_session('a', today)],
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

  group('completed sessions only (#153)', () {
    final yesterday = today.subtract(const Duration(days: 1));
    final twoDaysAgo = today.subtract(const Duration(days: 2));

    test('manual-entry-only day does not extend or keep yesterday streak alive',
        () {
      // Yesterday had a manual entry only; today is empty -> streak is 0.
      final yesterdayManual = StreakService.compute(
        entries: [_entry('e_y', yesterday)],
        goals: const [],
        totalPomodoros: 0,
        bonusXp: 0,
      );
      expect(yesterdayManual.currentStreak, 0);
      expect(yesterdayManual.longestStreak, 0);
      expect(yesterdayManual.last7DaysCompleted.last, isFalse);

      // Two days ago completed a session, yesterday only had a manual entry ->
      // streak is broken (0), even though yesterday has a logged hour.
      final brokenByManualOnly = StreakService.compute(
        entries: [_entry('e_y', yesterday)],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [_session('p_2', twoDaysAgo)],
      );
      expect(brokenByManualOnly.currentStreak, 0);
      expect(brokenByManualOnly.longestStreak, 1);

      // Yesterday completed a session, today only has a manual entry ->
      // streak stays at 1 (does not extend to 2), and today earns 15 XP.
      final todayManualAfterSession = StreakService.compute(
        entries: [_entry('e_t', today)],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [_session('p_y', yesterday, xpEarned: 55)],
      );
      expect(todayManualAfterSession.currentStreak, 1);
      expect(todayManualAfterSession.longestStreak, 1);
      expect(todayManualAfterSession.last7DaysCompleted.last, isFalse);
      expect(todayManualAfterSession.totalXp, 70);
      expect(
        todayManualAfterSession.weeklyXp,
        // Manual entry today always counts in weeklyXp; yesterday's session
        // counts only when it falls in the same Monday-first week.
        today.weekday == DateTime.monday ? 15 : 70,
      );
    });

    test('habit-check-in-only day does not extend or keep a streak alive', () {
      final brokenByHabitOnly = StreakService.compute(
        entries: const [],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [_session('p_2', twoDaysAgo)],
        habitCheckins: [
          HabitCheckin.forDay(habitId: 'h1', date: formatDateKey(yesterday)),
          HabitCheckin.forDay(habitId: 'h1', date: formatDateKey(today)),
        ],
      );
      expect(brokenByHabitOnly.currentStreak, 0);
      expect(brokenByHabitOnly.longestStreak, 1);
      expect(brokenByHabitOnly.last7DaysCompleted.last, isFalse);
    });

    test('single completed non-manual pomodoro session keeps the streak', () {
      final s = StreakService.compute(
        entries: const [],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [_session('p_1', today)],
      );
      expect(s.currentStreak, 1);
      expect(s.longestStreak, 1);
      expect(s.last7DaysCompleted.last, isTrue);
    });

    test('cancelled, abandoned, interrupted and manual sessions do not count',
        () {
      final cancelled = _session(
        'p_cancel',
        today,
        endedReason: PomodoroSession.reasonCancelled,
        xpEarned: 0,
      );
      final abandoned = _session(
        'p_abandon',
        today,
        endedReason: PomodoroSession.reasonAbandoned,
        xpEarned: 0,
      );
      final interrupted = _session(
        'p_interrupt',
        today,
        isManual: true,
        endedReason: PomodoroSession.reasonAbandoned,
        xpEarned: 0,
      );
      final manualFlagged = _session(
        'p_manual',
        today,
        isManual: true,
        endedReason: PomodoroSession.reasonManual,
        xpEarned: 0,
      );
      final manualReasonOnly = _session(
        'p_manual_reason',
        today,
        isManual: false,
        endedReason: PomodoroSession.reasonManual,
        xpEarned: 0,
      );

      for (final row in [
        cancelled,
        abandoned,
        interrupted,
        manualFlagged,
        manualReasonOnly,
      ]) {
        final s = StreakService.compute(
          entries: const [],
          goals: const [],
          totalPomodoros: 0,
          bonusXp: 0,
          pomodoroSessions: [row],
        );
        expect(s.currentStreak, 0, reason: '${row.id} must not count');
        expect(s.last7DaysCompleted.last, isFalse,
            reason: '${row.id} must not mark today completed');
        expect(
          StreakService.hasActivityOn(
            dateKey: formatDateKey(today),
            entries: const [],
            pomodoroSessions: [row],
          ),
          isFalse,
          reason: '${row.id} must not satisfy hasActivityOn',
        );
      }
    });

    test('midnight-crossing completed session counts for its start day', () {
      // Started at 23:50 yesterday, finished after midnight today -> filed on
      // yesterday's date key.
      final start = DateTime(yesterday.year, yesterday.month, yesterday.day, 23, 50);
      final startKey = formatDateKey(start);
      final todayKey = formatDateKey(today);
      final midnightSession = PomodoroSession(
        id: 'p_midnight',
        date: startKey,
        startedAt: start.millisecondsSinceEpoch,
        durationMinutes: 25,
        endedReason: PomodoroSession.reasonCompleted,
        isManual: false,
        xpEarned: 55,
      );

      final s = StreakService.compute(
        entries: const [],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [midnightSession],
      );
      expect(s.currentStreak, 1);
      // Yesterday is index 5, today is index 6.
      expect(s.last7DaysCompleted[5], isTrue);
      expect(s.last7DaysCompleted[6], isFalse);
      expect(
        StreakService.hasActivityOn(
          dateKey: startKey,
          entries: const [],
          pomodoroSessions: [midnightSession],
        ),
        isTrue,
      );
      expect(
        StreakService.hasActivityOn(
          dateKey: todayKey,
          entries: const [],
          pomodoroSessions: [midnightSession],
        ),
        isFalse,
      );
    });

    test('monthly repair uses completed sessions only and restores the streak',
        () {
      // Manual entry or habit two days ago does NOT make repair available.
      expect(
        StreakService.canRepairStreak(
          entries: [_entry('e_2', twoDaysAgo)],
          habitCheckins: [
            HabitCheckin.forDay(habitId: 'h1', date: formatDateKey(twoDaysAgo)),
          ],
          now: today,
        ),
        isFalse,
      );

      // Completed session two days ago + manual entry yesterday: yesterday is
      // still considered missed, so repair IS available.
      final sessions = [_session('p_2', twoDaysAgo)];
      final manualYesterday = [_entry('e_y', yesterday)];
      expect(
        StreakService.canRepairStreak(
          entries: manualYesterday,
          pomodoroSessions: sessions,
          now: today,
        ),
        isTrue,
      );

      final beforeRepair = StreakService.compute(
        entries: manualYesterday,
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: sessions,
      );
      expect(beforeRepair.currentStreak, 0);

      // Applying buildRepairEntry restores the streak to 2 (twoDaysAgo + repair).
      final repair = StreakService.buildRepairEntry(now: today);
      final afterRepair = StreakService.compute(
        entries: [...manualYesterday, repair],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: sessions,
      );
      expect(afterRepair.currentStreak, 2);
      expect(
        StreakService.canRepairStreak(
          entries: [...manualYesterday, repair],
          pomodoroSessions: sessions,
          now: today,
        ),
        isFalse,
      );
    });
  });

  group('minimum session length (#165)', () {
    final yesterday = today.subtract(const Duration(days: 1));
    final twoDaysAgo = today.subtract(const Duration(days: 2));

    test('exactly the minimum keeps the streak', () {
      final s = StreakService.compute(
        entries: const [],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [
          _session(
            'p_min',
            today,
            durationMinutes: StreakService.minStreakSessionMinutes,
          ),
        ],
      );
      expect(s.currentStreak, 1);
      expect(s.last7DaysCompleted.last, isTrue);
    });

    test('one minute under the minimum does not', () {
      final s = StreakService.compute(
        entries: const [],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [
          _session('p_y', yesterday),
          _session(
            'p_short',
            today,
            durationMinutes: StreakService.minStreakSessionMinutes - 1,
          ),
        ],
      );
      // Yesterday still counts while today is empty, so the streak does not
      // extend: it stays at yesterday's single day.
      expect(s.currentStreak, 1);
      expect(s.longestStreak, 1);
      expect(s.last7DaysCompleted.last, isFalse);
    });

    test('the one-minute session does not keep the streak', () {
      final s = StreakService.compute(
        entries: const [],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [_session('p_tiny', today, durationMinutes: 1)],
      );
      expect(s.currentStreak, 0);
      expect(s.longestStreak, 0);
    });

    test('a short session still earns its XP and counts as a session', () {
      final s = StreakService.compute(
        entries: const [],
        goals: const [],
        totalPomodoros: 1,
        bonusXp: 0,
        pomodoroSessions: [_session('p_short', today, durationMinutes: 10, xpEarned: 20)],
      );
      expect(s.totalXp, 20, reason: 'the XP economy does not move (#165)');
      expect(s.currentStreak, 0);
    });

    test('short sessions never build a longest streak', () {
      final s = StreakService.compute(
        entries: const [],
        goals: const [],
        totalPomodoros: 3,
        bonusXp: 0,
        pomodoroSessions: [
          for (var i = 0; i < 3; i++)
            _session('p_$i', today.subtract(Duration(days: i)), durationMinutes: 10),
        ],
      );
      expect(s.currentStreak, 0);
      expect(s.longestStreak, 0);
    });

    test('a short session does not make the day repair-eligible', () {
      final canRepair = StreakService.canRepairStreak(
        entries: const [],
        pomodoroSessions: [
          _session('p_2', twoDaysAgo, durationMinutes: 10),
        ],
        lastRepairMonth: null,
        now: today,
      );
      expect(canRepair, isFalse);
    });

    test('hasActivityOn ignores short sessions', () {
      final key = formatDateKey(today);
      expect(
        StreakService.hasActivityOn(
          dateKey: key,
          entries: const [],
          pomodoroSessions: [_session('p_ok', today)],
        ),
        isTrue,
      );
      expect(
        StreakService.hasActivityOn(
          dateKey: key,
          entries: const [],
          pomodoroSessions: [
            _session(
              'p_short',
              today,
              durationMinutes: StreakService.minStreakSessionMinutes - 1,
            ),
          ],
        ),
        isFalse,
      );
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

    test('a day with only a habit check-in does not keep the streak', () {
      final today = formatDateKey(DateTime.now());
      final yesterday = formatDateKey(
        DateTime.now().subtract(const Duration(days: 1)),
      );

      final summary = summaryWith(
        habits: [tick('h1', yesterday), tick('h1', today)],
      );

      expect(summary.currentStreak, 0);
      expect(summary.last7DaysCompleted.last, isFalse);
      expect(summary.totalXp, 2 * StreakService.habitCheckinXp);
    });

    test('a habit-only week keeps streak at zero while still awarding XP', () {
      final habitWeek = <HabitCheckin>[];
      for (var i = 0; i < 7; i++) {
        final key = formatDateKey(
          DateTime.now().subtract(Duration(days: i)),
        );
        habitWeek.add(tick('h1', key));
      }

      final byHabits = summaryWith(habits: habitWeek);

      expect(byHabits.currentStreak, 0);
      expect(byHabits.last7DaysCompleted.every((d) => !d), isTrue);
      expect(byHabits.totalXp, 7 * StreakService.habitCheckinXp);
    });

    test('a habit on a day with a completed session does not double the day',
        () {
      final now = DateTime.now();
      final today = formatDateKey(now);
      final withSessionOnly = summaryWith(
        sessions: [_session('p1', now, xpEarned: 55)],
      );
      final withBoth = summaryWith(
        sessions: [_session('p1', now, xpEarned: 55)],
        habits: [tick('h1', today)],
      );

      expect(withBoth.currentStreak, withSessionOnly.currentStreak);
      expect(withBoth.last7DaysCompleted, withSessionOnly.last7DaysCompleted);
      // The day is one day; the XP is one award per source.
      expect(
        withBoth.totalXp,
        withSessionOnly.totalXp + StreakService.habitCheckinXp,
      );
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

    test('a missed habit does not break a session-earned streak', () {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));

      // Ticked yesterday, missed today, both days have completed sessions.
      final summary = summaryWith(
        habits: [tick('h1', formatDateKey(yesterday))],
        sessions: [
          _session('p1', yesterday),
          _session('p2', now),
        ],
      );

      expect(summary.currentStreak, 2);
    });

    test('hasActivityOn sees completed sessions and repair notes only', () {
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
        isFalse,
      );
      expect(
        StreakService.hasActivityOn(
          dateKey: day,
          entries: [
            JournalEntry(
              id: 'e1',
              date: day,
              hour: 9,
              text: 'يدوي',
              category: 'عمل',
              mood: '😊',
            ),
          ],
        ),
        isFalse,
      );
      expect(
        StreakService.hasActivityOn(
          dateKey: day,
          entries: [
            JournalEntry(
              id: 'repair_$day',
              date: day,
              hour: 12,
              text: 'repair',
              category: 'تطوير ذاتي',
              source: JournalEntry.sourceAi,
            ),
          ],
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
