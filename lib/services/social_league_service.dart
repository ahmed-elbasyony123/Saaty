import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import 'app_log.dart';
import 'clerk_auth_service.dart';
import 'streak_service.dart';

class SocialLeagueService {
  /// Returns the Monday of the current week as YYYY-MM-DD.
  /// Every league row is scoped to this date so the league resets weekly.
  static String currentWeekStart() {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    return formatDateKey(monday);
  }

  static Future<List<LeaderboardPlayer>> fetchLiveLeaderboard({
    required AppSettings settings,
    required int userXp,
    required int userStreak,
  }) async {
    final baseUrl = settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final anonKey = settings.supabaseAnonKey.trim();

    if (baseUrl.isEmpty || anonKey.isEmpty) {
      return StreakService.buildWeeklyLeaderboard(
        userName: settings.displayName,
        avatarEmoji: settings.avatarEmoji,
        userXp: userXp,
        userStreak: userStreak,
      );
    }

    final weekStart = currentWeekStart();
    final accessToken = await ClerkAuthService.instance.sessionToken();
    if (ClerkAuthService.isConfigured && accessToken == null) {
      return StreakService.buildWeeklyLeaderboard(
        userName: settings.displayName,
        avatarEmoji: settings.avatarEmoji,
        userXp: userXp,
        userStreak: userStreak,
      );
    }

    try {
      final headers = settings.supabaseHeaders(accessToken: accessToken);

      // Push current user's weekly XP & streak to the live league table.
      final pushRes = await http.post(
        Uri.parse('$baseUrl/rest/v1/saaty_leaderboard'),
        headers: headers,
        body: jsonEncode({
          'user_id': settings.syncUserId,
          'display_name': settings.displayName,
          'avatar_emoji': settings.avatarEmoji,
          'xp': userXp,
          'streak_days': userStreak,
          'week_start': weekStart,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        }),
      ).timeout(const Duration(seconds: 15));
      if (pushRes.statusCode < 200 || pushRes.statusCode >= 300) {
        logError(
          'weeklyLeaderboardPush',
          'status ${pushRes.statusCode}: ${pushRes.body}',
          null,
        );
      }

      // Fetch top 30 players in this week's live league.
      final res = await http.get(
        Uri.parse(
          '$baseUrl/rest/v1/saaty_leaderboard?week_start=eq.$weekStart&order=xp.desc&limit=30',
        ),
        headers: headers,
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final rows = jsonDecode(res.body) as List<dynamic>;
        if (rows.isNotEmpty) {
          return rows.map((raw) {
            final m = raw as Map<String, dynamic>;
            final uid = m['user_id'] as String? ?? '';
            return LeaderboardPlayer(
              id: uid,
              name: m['display_name'] as String? ?? 'مستخدم ساعتي',
              avatarEmoji: m['avatar_emoji'] as String? ?? '🔥',
              xp: (m['xp'] as num?)?.toInt() ?? 0,
              streakDays: (m['streak_days'] as num?)?.toInt() ?? 0,
              isCurrentUser: uid == settings.syncUserId,
            );
          }).toList();
        }
      } else {
        logError(
          'weeklyLeaderboardFetch',
          'status ${res.statusCode}: ${res.body}',
          null,
        );
      }
    } catch (e, st) {
      logError('weeklyLeaderboard', e, st);
      // Fall back cleanly to the local user only.
    }

    return StreakService.buildWeeklyLeaderboard(
      userName: settings.displayName,
      avatarEmoji: settings.avatarEmoji,
      userXp: userXp,
      userStreak: userStreak,
    );
  }
}
