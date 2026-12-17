import '../models/app_models.dart';

class StreakSummary {
  final int currentStreak;
  final int longestStreak;
  final int totalXp;
  final int weeklyXp;
  final int freezesUsed;
  final String leagueName;
  final String leagueEmoji;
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
    required this.last7DaysCompleted,
    required this.last7DaysLabels,
  });
}

class StreakService {
  static const _arabicWeekdays = [
    'اثنين',
    'ثلاثاء',
    'أربعاء',
    'خميس',
    'جمعة',
    'سبت',
    'أحد',
  ];

  static StreakSummary compute({
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required int totalPomodoros,
    required int bonusXp,
    int streakFreezes = 0,
  }) {
    final activeDates = entries.map((e) => e.date).toSet();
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
      // Gap day: use a freeze only when it bridges to an earlier active day.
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

    // XP calculation: 15 XP per logged hour + 25 XP per pomodoro + 50 XP per completed milestone + bonus
    final completedMilestones = goals.fold<int>(
      0,
      (sum, g) => sum + g.milestones.where((m) => m.done).length,
    );
    // Weekly XP: 15 XP for each entry logged since Monday of this week.
    final weekStart = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    final weekStartKey = formatDateKey(weekStart);
    final weeklyEntries =
        entries.where((e) => e.date.compareTo(weekStartKey) >= 0).length;
    final weeklyXp = weeklyEntries * 15;

    final totalXp = (entries.length * 15) +
        (totalPomodoros * 25) +
        (completedMilestones * 50) +
        bonusXp;

    String league = 'الدوري البرونزي';
    String emoji = '🥉';
    if (totalXp >= 1500) {
      league = 'الدوري الماسي';
      emoji = '💎';
    } else if (totalXp >= 900) {
      league = 'الدوري الياقوتي';
      emoji = '🔴';
    } else if (totalXp >= 450) {
      league = 'الدوري الذهبي';
      emoji = '🥇';
    } else if (totalXp >= 200) {
      league = 'الدوري الفضي';
      emoji = '🥈';
    }

    return StreakSummary(
      currentStreak: current,
      longestStreak: longest,
      totalXp: totalXp,
      weeklyXp: weeklyXp,
      freezesUsed: freezesUsed,
      leagueName: league,
      leagueEmoji: emoji,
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
