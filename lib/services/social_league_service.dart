import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import 'streak_service.dart';

class SocialLeagueService {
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
        userXp: userXp,
        userStreak: userStreak,
      );
    }

    try {
      final headers = {
        'apikey': anonKey,
        'Authorization': 'Bearer $anonKey',
        'Content-Type': 'application/json',
        'Prefer': 'resolution=merge-duplicates',
      };

      // Push current user's XP & streak to live league table
      await http.post(
        Uri.parse('$baseUrl/rest/v1/saaty_leaderboard'),
        headers: headers,
        body: jsonEncode({
          'user_id': settings.syncUserId,
          'display_name': settings.displayName,
          'avatar_emoji': settings.avatarEmoji,
          'xp': userXp,
          'streak_days': userStreak,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        }),
      );

      // Fetch top 30 players in the live league
      final res = await http.get(
        Uri.parse('$baseUrl/rest/v1/saaty_leaderboard?order=xp.desc&limit=30'),
        headers: headers,
      );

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
      }
    } catch (_) {
      // Fall back cleanly to offline peers
    }

    return StreakService.buildWeeklyLeaderboard(
      userName: settings.displayName,
      userXp: userXp,
      userStreak: userStreak,
    );
  }
}
