import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import 'app_log.dart';
import 'clerk_auth_service.dart';

class FocusRoom {
  final String id;
  final String code;
  final String title;
  final String emoji;
  final int durationMin;
  final String ownerId;
  final bool isPrivate;
  final int createdAt;
  final int activeMembers;

  const FocusRoom({
    required this.id,
    required this.code,
    required this.title,
    required this.emoji,
    required this.durationMin,
    required this.ownerId,
    required this.isPrivate,
    required this.createdAt,
    this.activeMembers = 0,
  });

  factory FocusRoom.fromJson(Map<String, dynamic> m, {int activeMembers = 0}) {
    return FocusRoom(
      id: m['id'] as String? ?? '',
      code: m['code'] as String? ?? '',
      title: m['title'] as String? ?? 'غرفة تركيز',
      emoji: m['emoji'] as String? ?? '🚀',
      durationMin: (m['duration_min'] as num?)?.toInt() ?? 25,
      ownerId: m['owner_id'] as String? ?? '',
      isPrivate: (m['is_private'] as bool?) ?? false,
      createdAt: (m['created_at'] as num?)?.toInt() ?? 0,
      activeMembers: activeMembers,
    );
  }
}

class FocusRoomMember {
  final String userId;
  final String displayName;
  final String avatarEmoji;
  final String statusText;
  final int lastSeenAt;

  const FocusRoomMember({
    required this.userId,
    required this.displayName,
    required this.avatarEmoji,
    required this.statusText,
    required this.lastSeenAt,
  });

  factory FocusRoomMember.fromJson(Map<String, dynamic> m) {
    return FocusRoomMember(
      userId: m['user_id'] as String? ?? '',
      displayName: m['display_name'] as String? ?? 'مستخدم',
      avatarEmoji: m['avatar_emoji'] as String? ?? '🔥',
      statusText: m['status_text'] as String? ?? 'يركّز الآن 🔥',
      lastSeenAt: (m['last_seen_at'] as num?)?.toInt() ?? 0,
    );
  }
}

class FocusRoomResult<T> {
  final bool ok;
  final T? data;
  final String message;
  const FocusRoomResult({required this.ok, this.data, this.message = ''});
}

class FocusRoomService {
  static const activeWindowMs = 90 * 1000;
  static const _tableRooms = 'saaty_focus_rooms';
  static const _tableMembers = 'saaty_room_members';

  static String _base(AppSettings s) =>
      s.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');

  static bool canUse(AppSettings s) {
    if (_base(s).isEmpty || s.supabaseAnonKey.trim().isEmpty) return false;
    if (ClerkAuthService.isConfigured) return ClerkAuthService.instance.isSignedIn;
    return true;
  }

  static Future<Map<String, String>?> _headers(AppSettings s) async {
    final base = _base(s);
    if (base.isEmpty || s.supabaseAnonKey.trim().isEmpty) return null;
    final token = await ClerkAuthService.instance.sessionToken();
    if (ClerkAuthService.isConfigured && token == null) return null;
    return s.supabaseHeaders(accessToken: token);
  }

  static Future<List<FocusRoom>> fetchPublicRooms(AppSettings settings) async {
    final base = _base(settings);
    final headers = await _headers(settings);
    if (headers == null) return [];
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final roomsRes = await http.get(
        Uri.parse('$base/rest/v1/$_tableRooms?is_private=eq.false&order=created_at.desc&limit=50'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));
      if (roomsRes.statusCode != 200) {
        logError('focusRoomsFetch', 'status ${roomsRes.statusCode}: ${roomsRes.body}', null);
        return [];
      }
      final rows = (jsonDecode(roomsRes.body) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      // Active member counts.
      final counts = <String, int>{};
      final activeRes = await http.get(
        Uri.parse('$base/rest/v1/$_tableMembers?select=room_id&last_seen_at=gte.${now - activeWindowMs}'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));
      if (activeRes.statusCode == 200) {
        final aRows = (jsonDecode(activeRes.body) as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList();
        for (final r in aRows) {
          final rid = r['room_id'] as String? ?? '';
          counts[rid] = (counts[rid] ?? 0) + 1;
        }
      }
      return rows
          .map((r) => FocusRoom.fromJson(r, activeMembers: counts[r['id']] ?? 0))
          .toList();
    } catch (e, st) {
      logError('focusRoomsFetch', e, st);
      return [];
    }
  }

  static String _generateCode() {
    final n = DateTime.now().millisecondsSinceEpoch % 9000 + 1000;
    return 'ROOM-$n';
  }

  static Future<FocusRoomResult<FocusRoom>> createRoom(
    AppSettings settings, {
    required String title,
    String emoji = '🚀',
    int durationMin = 25,
    bool isPrivate = true,
  }) async {
    final base = _base(settings);
    final headers = await _headers(settings);
    if (headers == null) {
      return const FocusRoomResult(ok: false, message: 'سجّل الدخول أولاً لإنشاء غرفة.');
    }
    final id = 'room_${DateTime.now().millisecondsSinceEpoch}';
    final code = _generateCode();
    final now = DateTime.now().millisecondsSinceEpoch;
    final row = {
      'id': id,
      'code': code,
      'title': title.trim().isEmpty ? 'غرفة تركيز' : title.trim(),
      'emoji': emoji,
      'duration_min': durationMin,
      'owner_id': settings.syncUserId,
      'is_private': isPrivate,
      'created_at': now,
      'updated_at': now,
    };
    try {
      final res = await http.post(
        Uri.parse('$base/rest/v1/$_tableRooms'),
        headers: headers,
        body: jsonEncode(row),
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode >= 300) {
        logError('focusRoomCreate', 'status ${res.statusCode}: ${res.body}', null);
        return FocusRoomResult(ok: false, message: 'تعذر إنشاء الغرفة (${res.statusCode}).');
      }
      return FocusRoomResult(ok: true, data: FocusRoom.fromJson(row), message: code);
    } catch (e, st) {
      logError('focusRoomCreate', e, st);
      return FocusRoomResult(ok: false, message: 'تعذر الاتصال بالسحابة.');
    }
  }

  static Future<FocusRoomResult<FocusRoom>> findRoomByCode(
    AppSettings settings,
    String code,
  ) async {
    final base = _base(settings);
    final headers = await _headers(settings);
    if (headers == null) {
      return const FocusRoomResult(ok: false, message: 'سجّل الدخول أولاً.');
    }
    final c = code.trim().toUpperCase();
    if (c.isEmpty) {
      return const FocusRoomResult(ok: false, message: 'أدخل كود الغرفة.');
    }
    try {
      final res = await http.get(
        Uri.parse('$base/rest/v1/$_tableRooms?code=eq.${Uri.encodeComponent(c)}&limit=1'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        return FocusRoomResult(ok: false, message: 'تعذر البحث (${res.statusCode}).');
      }
      final rows = (jsonDecode(res.body) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      if (rows.isEmpty) {
        return const FocusRoomResult(ok: false, message: 'لم يتم العثور على غرفة بهذا الكود.');
      }
      return FocusRoomResult(ok: true, data: FocusRoom.fromJson(rows.first));
    } catch (e, st) {
      logError('focusRoomFind', e, st);
      return const FocusRoomResult(ok: false, message: 'تعذر الاتصال بالسحابة.');
    }
  }

  static Future<bool> upsertMember(
    AppSettings settings, {
    required String roomId,
    required String displayName,
    required String avatarEmoji,
    String statusText = 'يركّز الآن 🔥',
  }) async {
    final base = _base(settings);
    final headers = await _headers(settings);
    if (headers == null) return false;
    final now = DateTime.now().millisecondsSinceEpoch;
    final row = {
      'room_id': roomId,
      'user_id': settings.syncUserId,
      'display_name': displayName,
      'avatar_emoji': avatarEmoji,
      'status_text': statusText,
      'joined_at': now,
      'last_seen_at': now,
    };
    try {
      final res = await http.post(
        Uri.parse('$base/rest/v1/$_tableMembers'),
        headers: headers,
        body: jsonEncode(row),
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode >= 300) {
        logError('focusRoomUpsertMember', 'status ${res.statusCode}: ${res.body}', null);
        return false;
      }
      return true;
    } catch (e, st) {
      logError('focusRoomUpsertMember', e, st);
      return false;
    }
  }

  static Future<void> heartbeat(AppSettings settings, String roomId) async {
    final base = _base(settings);
    final headers = await _headers(settings);
    if (headers == null) return;
    final uid = Uri.encodeComponent(settings.syncUserId);
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      await http.patch(
        Uri.parse('$base/rest/v1/$_tableMembers?room_id=eq.${Uri.encodeComponent(roomId)}&user_id=eq.$uid'),
        headers: headers,
        body: jsonEncode({'last_seen_at': now}),
      ).timeout(const Duration(seconds: 15));
    } catch (e, st) {
      logError('focusRoomHeartbeat', e, st);
    }
  }

  static Future<void> updateStatus(
    AppSettings settings, {
    required String roomId,
    required String statusText,
  }) async {
    final base = _base(settings);
    final headers = await _headers(settings);
    if (headers == null) return;
    final uid = Uri.encodeComponent(settings.syncUserId);
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      await http.patch(
        Uri.parse('$base/rest/v1/$_tableMembers?room_id=eq.${Uri.encodeComponent(roomId)}&user_id=eq.$uid'),
        headers: headers,
        body: jsonEncode({'status_text': statusText, 'last_seen_at': now}),
      ).timeout(const Duration(seconds: 15));
    } catch (e, st) {
      logError('focusRoomUpdateStatus', e, st);
    }
  }

  static Future<List<FocusRoomMember>> fetchActiveMembers(
    AppSettings settings,
    String roomId,
  ) async {
    final base = _base(settings);
    final headers = await _headers(settings);
    if (headers == null) return [];
    final now = DateTime.now().millisecondsSinceEpoch;
    final cutoff = now - activeWindowMs;
    try {
      final res = await http.get(
        Uri.parse('$base/rest/v1/$_tableMembers?room_id=eq.${Uri.encodeComponent(roomId)}&last_seen_at=gte.$cutoff&order=last_seen_at.desc&limit=50'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        logError('focusRoomMembers', 'status ${res.statusCode}: ${res.body}', null);
        return [];
      }
      final rows = (jsonDecode(res.body) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      return rows
          .map(FocusRoomMember.fromJson)
          .where((m) => m.lastSeenAt >= cutoff)
          .toList();
    } catch (e, st) {
      logError('focusRoomMembers', e, st);
      return [];
    }
  }

  static Future<void> leaveRoom(AppSettings settings, String roomId) async {
    final base = _base(settings);
    final headers = await _headers(settings);
    if (headers == null) return;
    final uid = Uri.encodeComponent(settings.syncUserId);
    try {
      await http.delete(
        Uri.parse('$base/rest/v1/$_tableMembers?room_id=eq.${Uri.encodeComponent(roomId)}&user_id=eq.$uid'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));
    } catch (e, st) {
      logError('focusRoomLeave', e, st);
    }
  }
}
