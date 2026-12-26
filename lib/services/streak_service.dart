import '../models/app_models.dart';

class StreakSummary {
  final int currentStreak;
  final int longestStreak;
  final int totalXp;
  final int weeklyXp;
  final int freezesUsed;
  final String leagueName;
  final String leagueEmoji;
  final String? nextLeagueName;
  final int xpToNextLeague;
  final int level;
  final int currentLevelXp;
  final int nextLevelXpRequired;
  final double streakMultiplier;
  final List<bool> last7DaysCompleted; // index 0 = 6 days ago .. index 6 = today
  final List<String> last7DaysLabels;

  StreakSummary({
    required this.currentStreak,
    required this.longestStreak,
    required this.totalXp,
    required this.weeklyXp,
    this.freezesUsed = 0,
    required this.leagueName,
    required this.leagueEmoji,
    this.nextLeagueName,
    this.xpToNextLeague = 0,
    this.level = 1,
    this.currentLevelXp = 0,
    this.nextLevelXpRequired = 100,
    this.streakMultiplier = 1.0,
    required this.last7DaysCompleted,
    required this.last7DaysLabels,
  });

  double get levelProgress {
    if (nextLevelXpRequired <= 0) return 1.0;
    return (currentLevelXp / nextLevelXpRequired).clamp(0.0, 1.0);
  }
}

class _LeagueTier {
  final int minXp;
  final String name;
  final String emoji;
  const _LeagueTier(this.minXp, this.name, this.emoji);
}

class StreakService {
  static const String lastRepairMonthPrefsKey =
      'saaty_last_streak_repair_month_v1';

  /// XP for one habit ticked on one day (#103).
  ///
  /// Small on purpose: a habit must be noticed without out-earning focus work
  /// (a 50-minute session is around 100 XP), and it is computed from the
  /// check-in rows rather than stored, so un-ticking removes it.
  static const int habitCheckinXp = 5;

  static bool _isStreakRepairEntry(JournalEntry e) =>
      e.id.startsWith('repair_') && e.source == JournalEntry.sourceAi;

  /// Dates that earn or preserve a daily streak (#153):
  /// - completed non-manual Pomodoro sessions (`countsAsSession && !isManual`
  ///   and not [PomodoroSession.reasonManual])
  /// - the app's own monthly free streak repair note (`repair_*`, `sourceAi`)
  ///
  /// Manual journal entries and habit check-ins still earn XP and count
  /// elsewhere (logged hours, goals, insights), but never move the streak.
  static Set<String> _streakActiveDates({
    required List<JournalEntry> entries,
    required List<PomodoroSession> pomodoroSessions,
  }) =>
      <String>{
        for (final p in pomodoroSessions)
          if (p.countsAsSession &&
              !p.isManual &&
              p.endedReason != PomodoroSession.reasonManual)
            p.date,
        for (final e in entries)
          if (_isStreakRepairEntry(e)) e.date,
      };

  /// True when [dateKey] carries streak-qualifying activity: a completed
  /// non-manual focus session (or a redeemed monthly streak repair note)
  /// (#153).
  static bool hasActivityOn({
    required String dateKey,
    required List<JournalEntry> entries,
    List<PomodoroSession> pomodoroSessions = const [],
    List<HabitCheckin> habitCheckins = const [],
  }) =>
      _streakActiveDates(
        entries: entries,
        pomodoroSessions: pomodoroSessions,
      ).contains(dateKey);

  /// Returns `YYYY-MM` for the calendar month of [dt].
  static String monthKeyFor(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';

  /// Returns true when the user missed yesterday, had a completed focus session
  /// two days ago (so a streak was broken by that single missed day), and
  /// hasn't used their one free monthly streak repair yet this calendar month
  /// (#153).
  static bool canRepairStreak({
    required List<JournalEntry> entries,
    List<PomodoroSession> pomodoroSessions = const [],
    List<HabitCheckin> habitCheckins = const [],
    String? lastRepairMonth,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    if (lastRepairMonth == monthKeyFor(today)) return false;

    final activeDates = _streakActiveDates(
      entries: entries,
      pomodoroSessions: pomodoroSessions,
    );
    final yesterdayKey = formatDateKey(today.subtract(const Duration(days: 1)));
    final twoDaysAgoKey =
        formatDateKey(today.subtract(const Duration(days: 2)));
    return !activeDates.contains(yesterdayKey) &&
        activeDates.contains(twoDaysAgoKey);
  }

  /// Builds the journal entry recorded for yesterday when the user redeems
  /// their monthly free streak repair.
  static JournalEntry buildRepairEntry({DateTime? now}) {
    final ref = now ?? DateTime.now();
    final yesterday =
        DateTime(ref.year, ref.month, ref.day).subtract(const Duration(days: 1));
    final yesterdayKey = formatDateKey(yesterday);
    return JournalEntry(
      id: 'repair_$yesterdayKey',
      date: yesterdayKey,
      hour: 12,
      text: '🛠️ تم إصلاح السلسلة مجاناً هذا الشهر',
      category: 'تطوير ذاتي',
      // A repair entry is the app's own note, not a session the user logged,
      // so it carries no mood and says where it came from.
      source: JournalEntry.sourceAi,
    );
  }

  static const _arabicWeekdays = [
    'اثنين',
    'ثلاثاء',
    'أربعاء',
    'خميس',
    'جمعة',
    'سبت',
    'أحد',
  ];

  /// League ladder. The old ladder topped out at 25,000 XP while the real XP
  /// economy (streak multipliers, Hard Mode bonuses, 300h focus achievements)
  /// pushes a committed user far past it, so the top tiers were unreachable
  /// dead weight. The rungs are retuned to a smoother curve and the ladder now
  /// keeps going well past the previous cap.
  static const List<_LeagueTier> _leagues = [
    _LeagueTier(0, 'الدوري البرونزي', '🥉'),
    _LeagueTier(250, 'الدوري الفضي', '🥈'),
    _LeagueTier(700, 'الدوري الذهبي', '🥇'),
    _LeagueTier(1500, 'الدوري البلاتيني', '💠'),
    _LeagueTier(3000, 'الدوري الياقوتي', '🔴'),
    _LeagueTier(5500, 'الدوري الزمردي', '🟢'),
    _LeagueTier(9000, 'الدوري الماسي', '💎'),
    _LeagueTier(14000, 'الدوري الأسطوري', '👑'),
    _LeagueTier(22000, 'دوري النخبة', '🏆'),
    _LeagueTier(35000, 'دوري الأبطال', '⚜️'),
    _LeagueTier(55000, 'دوري الخالدين', '🌟'),
    _LeagueTier(85000, 'دوري ساعو الأعظم', '🕰️'),
  ];

  /// Multiplier awarded for maintaining a longer daily streak.
  static double streakMultiplierFor(int streakDays) {
    if (streakDays >= 30) return 1.5;
    if (streakDays >= 14) return 1.4;
    if (streakDays >= 7) return 1.25;
    if (streakDays >= 3) return 1.1;
    return 1.0;
  }

  /// Duration-scaled XP reward for a Pomodoro session, with bonuses for
  /// longer deep-focus blocks, Hard Mode, and active daily streaks.
  static int calculatePomodoroXp({
    required int durationMinutes,
    bool hardMode = false,
    int currentStreak = 0,
  }) {
    final safeMin = durationMinutes.clamp(1, 360);
    int base = safeMin * 2;
    if (safeMin >= 60) {
      base += 40;
    } else if (safeMin >= 45) {
      base += 20;
    } else if (safeMin >= 25) {
      base += 5;
    }
    var multiplier = streakMultiplierFor(currentStreak);
    if (hardMode) {
      multiplier += 0.25;
    }
    return (base * multiplier).round();
  }

  /// Computes level progression from [totalXp] using a progressive curve:
  /// Level 1 needs 100 XP, Level 2 needs 160 XP, Level 3 needs 220 XP, etc.
  static ({int level, int currentLevelXp, int nextLevelXpRequired})
      computeLevel(int totalXp) {
    var remaining = totalXp < 0 ? 0 : totalXp;
    var level = 1;
    var needed = 100;
    while (remaining >= needed && level < 999) {
      remaining -= needed;
      level++;
      needed = 100 + (level - 1) * 60;
    }
    return (
      level: level,
      currentLevelXp: remaining,
      nextLevelXpRequired: needed,
    );
  }

  static StreakSummary compute({
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required int totalPomodoros,
    required int bonusXp,
    int streakFreezes = 0,
    List<PomodoroSession> pomodoroSessions = const [],
    List<HabitCheckin> habitCheckins = const [],
  }) {
    // Streaks only count completed non-manual Pomodoro sessions (plus the
    // app's monthly free repair note) (#153). Manual journal entries and habit
    // check-ins still contribute to XP below.
    final habitRows = [
      for (final c in habitCheckins)
        if (!c.isDeleted) c,
    ];
    final activeDates = _streakActiveDates(
      entries: entries,
      pomodoroSessions: pomodoroSessions,
    );
    final now = DateTime.now();

    // Calculate current streak (today or yesterday counts as active).
    // A streak freeze covers one missed day between active days.
    int current = 0;
    int freezesUsed = 0;
    var cursor = DateTime(now.year, now.month, now.day);
    if (!activeDates.contains(formatDateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    int freezesLeft = streakFreezes < 0 ? 0 : streakFreezes;
    DateTime? earliest;
    for (final d in activeDates) {
      final dt = DateTime.tryParse(d);
      if (dt != null && (earliest == null || dt.isBefore(earliest))) {
        earliest = dt;
      }
    }
    int guard = 0;
    while (guard++ < 400) {
      if (activeDates.contains(formatDateKey(cursor))) {
        current++;
        cursor = cursor.subtract(const Duration(days: 1));
        continue;
      }
      if (freezesLeft > 0 &&
          earliest != null &&
          !cursor.isBefore(earliest)) {
        freezesLeft--;
        freezesUsed++;
        cursor = cursor.subtract(const Duration(days: 1));
        continue;
      }
      break;
    }

    // Calculate longest streak
    final sortedDates = activeDates.toList()..sort();
    int longest = current;
    int run = 0;
    DateTime? prev;
    for (final dStr in sortedDates) {
      final dt = DateTime.tryParse(dStr);
      if (dt == null) continue;
      if (prev != null && dt.difference(prev).inDays == 1) {
        run++;
      } else {
        run = 1;
      }
      if (run > longest) longest = run;
      prev = dt;
    }

    // Last 7 days track
    final last7Done = <bool>[];
    final last7Labels = <String>[];
    for (int i = 6; i >= 0; i--) {
      final d = now.subtract(Duration(days: i));
      last7Done.add(activeDates.contains(formatDateKey(d)));
      last7Labels.add(_arabicWeekdays[(d.weekday - 1).clamp(0, 6)]);
    }

    // XP calculation:
    // - 15 XP per logged hour
    // - Recorded Pomodoro sessions earn their exact duration-scaled xpEarned
    // - Any legacy pomodoros before v7 keep 25 XP each
    // - 50 XP per completed milestone + bonusXp
    final completedMilestones = goals.fold<int>(
      0,
      (sum, g) => sum + g.milestones.where((m) => m.done).length,
    );

    final recordedPomoXp = pomodoroSessions.fold<int>(
      0,
      (sum, p) {
        if (!p.countsAsSession || p.isManual) return sum;
        return sum +
            (p.xpEarned > 0
                ? p.xpEarned
                : calculatePomodoroXp(
                    durationMinutes: p.durationMinutes,
                    hardMode: p.hardMode,
                  ));
      },
    );
    // Live means a completed live phase: manual, cancelled and abandoned rows
    // are all out, so the legacy XP maths does not shift (#92).
    final liveSessionsCount = pomodoroSessions
        .where((p) => p.countsAsSession && !p.isManual)
        .length;
    final legacyPomoCount =
        (totalPomodoros - liveSessionsCount).clamp(0, 1000000);
    final legacyPomoXp = legacyPomoCount * 25;

    final weekStart = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    final weekStartKey = formatDateKey(weekStart);
    final weeklyEntries =
        entries.where((e) => e.date.compareTo(weekStartKey) >= 0).length;
    final weeklyPomoXp = pomodoroSessions
        .where((p) =>
            p.countsAsSession &&
            !p.isManual &&
            p.date.compareTo(weekStartKey) >= 0)
        .fold<int>(
          0,
          (sum, p) =>
              sum +
              (p.xpEarned > 0
                  ? p.xpEarned
                  : calculatePomodoroXp(
                      durationMinutes: p.durationMinutes,
                      hardMode: p.hardMode,
                    )),
        );
    final weeklyHabitXp = habitRows
            .where((c) => c.date.compareTo(weekStartKey) >= 0)
            .length *
        habitCheckinXp;
    final weeklyXp = (weeklyEntries * 15) + weeklyPomoXp + weeklyHabitXp;

    // One XP award per habit per day, read from the rows: a habit ticked on
    // three days is three awards, and un-ticking a day removes one.
    final habitXp = habitRows.length * habitCheckinXp;

    final totalXp = (entries.length * 15) +
        recordedPomoXp +
        legacyPomoXp +
        (completedMilestones * 50) +
        habitXp +
        bonusXp;

    // Resolve current & next league from the 8-tier ladder
    var currentTierIdx = 0;
    for (int i = 0; i < _leagues.length; i++) {
      if (totalXp >= _leagues[i].minXp) {
        currentTierIdx = i;
      }
    }
    final currentTier = _leagues[currentTierIdx];
    final hasNext = currentTierIdx + 1 < _leagues.length;
    final nextTier = hasNext ? _leagues[currentTierIdx + 1] : null;
    final xpToNext =
        nextTier != null ? (nextTier.minXp - totalXp).clamp(0, 1000000) : 0;

    final lvl = computeLevel(totalXp);

    return StreakSummary(
      currentStreak: current,
      longestStreak: longest,
      totalXp: totalXp,
      weeklyXp: weeklyXp,
      freezesUsed: freezesUsed,
      leagueName: currentTier.name,
      leagueEmoji: currentTier.emoji,
      nextLeagueName: nextTier?.name,
      xpToNextLeague: xpToNext,
      level: lvl.level,
      currentLevelXp: lvl.currentLevelXp,
      nextLevelXpRequired: lvl.nextLevelXpRequired,
      streakMultiplier: streakMultiplierFor(current),
      last7DaysCompleted: last7Done,
      last7DaysLabels: last7Labels,
    );
  }

  /// Offline leaderboard: shows only the current user. Real other players
  /// come from Supabase through SocialLeagueService.
  static List<LeaderboardPlayer> buildWeeklyLeaderboard({
    required String userName,
    required int userXp,
    required int userStreak,
    String avatarEmoji = '🔥',
  }) {
    return [
      LeaderboardPlayer(
        id: 'me',
        name: userName.trim().isEmpty ? 'أنت' : userName.trim(),
        avatarEmoji: avatarEmoji,
        xp: userXp,
        streakDays: userStreak,
        isCurrentUser: true,
      ),
    ];
  }
}
