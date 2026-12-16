import '../models/app_models.dart';

class StreakSummary {
  final int currentStreak;
  final int longestStreak;
  final int totalXp;
  final String leagueName;
  final String leagueEmoji;
  final List<bool> last7DaysCompleted; // index 0 = 6 days ago .. index 6 = today
  final List<String> last7DaysLabels;

  StreakSummary({
    required this.currentStreak,
    required this.longestStreak,
    required this.totalXp,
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
    required int pomodorosToday,
    required int bonusXp,
  }) {
    final activeDates = entries.map((e) => e.date).toSet();
    final now = DateTime.now();

    // Calculate current streak (today or yesterday counts as active)
    int current = 0;
    var cursor = DateTime(now.year, now.month, now.day);
    if (!activeDates.contains(formatDateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (activeDates.contains(formatDateKey(cursor))) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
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
    final totalXp = (entries.length * 15) +
        (pomodorosToday * 25) +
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
      leagueName: league,
      leagueEmoji: emoji,
      last7DaysCompleted: last7Done,
      last7DaysLabels: last7Labels,
    );
  }

  static List<LeaderboardPlayer> buildWeeklyLeaderboard({
    required String userName,
    required int userXp,
    required int userStreak,
  }) {
    final peers = <LeaderboardPlayer>[
      LeaderboardPlayer(
        id: 'p1',
        name: 'عمر خالد',
        avatarEmoji: '🦁',
        xp: 420,
        streakDays: 12,
      ),
      LeaderboardPlayer(
        id: 'p2',
        name: 'سارة محمود',
        avatarEmoji: '🦊',
        xp: 345,
        streakDays: 9,
      ),
      LeaderboardPlayer(
        id: 'p3',
        name: 'يوسف طارق',
        avatarEmoji: '🦉',
        xp: 260,
        streakDays: 7,
      ),
      LeaderboardPlayer(
        id: 'p4',
        name: 'مريم أحمد',
        avatarEmoji: '🐼',
        xp: 185,
        streakDays: 5,
      ),
      LeaderboardPlayer(
        id: 'p5',
        name: 'كريم حسن',
        avatarEmoji: '🐯',
        xp: 120,
        streakDays: 4,
      ),
      LeaderboardPlayer(
        id: 'p6',
        name: 'نور علي',
        avatarEmoji: '🐨',
        xp: 75,
        streakDays: 2,
      ),
      LeaderboardPlayer(
        id: 'me',
        name: userName.trim().isEmpty ? 'أنت' : userName.trim(),
        avatarEmoji: '🔥',
        xp: userXp,
        streakDays: userStreak,
        isCurrentUser: true,
      ),
    ];
    peers.sort((a, b) => b.xp.compareTo(a.xp));
    return peers;
  }
}
