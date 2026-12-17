import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import 'app_log.dart';
import 'clerk_auth_service.dart';
import 'database_service.dart';
import 'security_service.dart';

class CloudSyncResult {
  final bool ok;
  final String message;
  CloudSyncResult(this.ok, this.message);
}

class CloudSyncService {
  /// True when the local copy must be uploaded.
  /// A missing remote row always means "upload".
  static bool localIsNewer(int localUpdatedAt, int? remoteUpdatedAt) =>
      remoteUpdatedAt == null || localUpdatedAt > remoteUpdatedAt;

  /// True when the remote copy must be applied locally.
  /// A missing local row always means "download".
  static bool remoteIsNewer(int remoteUpdatedAt, int? localUpdatedAt) =>
      localUpdatedAt == null || remoteUpdatedAt > localUpdatedAt;

  /// Converts one server row into a local entry (decrypts text when E2EE is on).
  static JournalEntry entryFromRemote(
    Map<String, dynamic> row,
    AppSettings settings,
  ) {
    final deletedAt = (row['deleted_at'] as num?)?.toInt();
    final rawText = (row['text'] as String?) ?? '';
    String text;
    if (deletedAt != null) {
      text = '';
    } else if (settings.e2eeEnabled && settings.e2eePassphrase.trim().isNotEmpty) {
      text = SecurityService.decryptText(rawText, settings.e2eePassphrase);
    } else {
      text = rawText;
    }
    return JournalEntry(
      id: row['id'] as String,
      date: row['date'] as String,
      hour: (row['hour'] as num).toInt(),
      text: text,
      category: row['category'] as String? ?? 'عمل',
      mood: row['mood'] as String? ?? '😊',
      goalId: row['goal_id'] as String?,
      updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
      deletedAt: deletedAt,
    );
  }

  /// Converts one local entry into a server row (encrypts text when E2EE is on).
  static Map<String, dynamic> entryToRemote(
    JournalEntry entry,
    AppSettings settings,
  ) {
    final json = entry.toCloudJson();
    json['deleted_at'] = entry.deletedAt;
    json['user_id'] = settings.syncUserId;
    if (entry.deletedAt != null) {
      // Tombstone: never keep the text on the server.
      json['text'] = '';
    } else if (settings.e2eeEnabled && settings.e2eePassphrase.trim().isNotEmpty) {
      json['text'] = SecurityService.encryptText(
        entry.text,
        settings.e2eePassphrase,
      );
    }
    return json;
  }

  static Future<CloudSyncResult> syncWithSupabase(AppSettings settings) async {
    final baseUrl = settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final anonKey = settings.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) {
      return CloudSyncResult(
        false,
        'أضف رابط Supabase والمفتاح (Anon Key) من الإعدادات أولاً.',
      );
    }
    if (settings.e2eeEnabled && settings.e2eePassphrase.trim().isEmpty) {
      return CloudSyncResult(false, 'أضف كلمة مرور التشفير أولاً.');
    }

    final accessToken = await ClerkAuthService.instance.sessionToken();
    if (ClerkAuthService.isConfigured && accessToken == null) {
      return CloudSyncResult(
        false,
        'سجّل الدخول بحسابك (Clerk) من الإعدادات أولاً لتشغيل المزامنة.',
      );
    }

    try {
      final headers = settings.supabaseHeaders(accessToken: accessToken);
      final userId = Uri.encodeComponent(settings.syncUserId);

      // 1. Pull remote rows for this user.
      final pullRes = await http.get(
        Uri.parse('$baseUrl/rest/v1/saaty_entries?user_id=eq.$userId&select=*'),
        headers: headers,
      );
      if (pullRes.statusCode != 200) {
        return CloudSyncResult(
          false,
          'فشل تنزيل البيانات (${pullRes.statusCode}). تأكد من تنفيذ ملف supabase_schema.sql.',
        );
      }
      final remoteRows = (jsonDecode(pullRes.body) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      final remoteById = <String, Map<String, dynamic>>{
        for (final row in remoteRows) row['id'] as String: row,
      };

      // 2. Merge by updated_at. The newest copy of each entry wins.
      final localAll = await DatabaseService.instance.getAllEntriesForSync();
      final localById = <String, JournalEntry>{
        for (final entry in localAll) entry.id: entry,
      };

      final toPush = <Map<String, dynamic>>[];
      for (final local in localAll) {
        final remoteUpdatedAt =
            (remoteById[local.id]?['updated_at'] as num?)?.toInt();
        if (localIsNewer(local.updatedAt, remoteUpdatedAt)) {
          toPush.add(entryToRemote(local, settings));
        }
      }

      var pulled = 0;
      for (final row in remoteRows) {
        final id = row['id'] as String;
        final local = localById[id];
        final remoteUpdatedAt = (row['updated_at'] as num?)?.toInt() ?? 0;
        if (remoteIsNewer(remoteUpdatedAt, local?.updatedAt)) {
          await DatabaseService.instance.upsertEntry(
            entryFromRemote(row, settings),
          );
          pulled++;
        }
      }

      // 3. Push only entries that are new or newer than the server copy.
      if (toPush.isNotEmpty) {
        final pushRes = await http.post(
          Uri.parse('$baseUrl/rest/v1/saaty_entries'),
          headers: headers,
          body: jsonEncode(toPush),
        );
        if (pushRes.statusCode >= 300) {
          return CloudSyncResult(
            false,
            'فشل رفع السجلات (${pushRes.statusCode}). تأكد من تنفيذ ملف supabase_schema.sql.',
          );
        }
      }

      final changes = pulled + toPush.length;
      if (changes == 0) {
        return CloudSyncResult(true, 'كل شيء متزامن بالفعل ✓');
      }
      return CloudSyncResult(
        true,
        'تمت المزامنة السحابية بنجاح (رفع ${toPush.length}، تنزيل $pulled سجل).',
      );
    } catch (e, st) {
      logError('cloudSync', e, st);
      return CloudSyncResult(false, 'تعذر الاتصال بالسحابة: $e');
    }
  }

  /// Deletes all cloud rows of the signed-in user (journal entries +
  /// leaderboard row). RLS allows a user to delete only their own rows.
  static Future<CloudSyncResult> deleteAllForUser(AppSettings settings) async {
    final baseUrl = settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final anonKey = settings.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) {
      return CloudSyncResult(false, 'تعذر الاتصال بالسحابة حالياً.');
    }
    final accessToken = await ClerkAuthService.instance.sessionToken();
    if (ClerkAuthService.isConfigured && accessToken == null) {
      return CloudSyncResult(false, 'سجّل الدخول أولاً لإعادة ضبط الحساب.');
    }
    try {
      final headers = Map<String, String>.from(
        settings.supabaseHeaders(accessToken: accessToken),
      )..remove('Prefer');
      final userId = Uri.encodeComponent(settings.syncUserId);
      final entriesRes = await http.delete(
        Uri.parse('$baseUrl/rest/v1/saaty_entries?user_id=eq.$userId'),
        headers: headers,
      );
      if (entriesRes.statusCode >= 300) {
        return CloudSyncResult(
          false,
          'فشل حذف سجلات السحابة (${entriesRes.statusCode}).',
        );
      }
      final leagueRes = await http.delete(
        Uri.parse('$baseUrl/rest/v1/saaty_leaderboard?user_id=eq.$userId'),
        headers: headers,
      );
      if (leagueRes.statusCode >= 300) {
        return CloudSyncResult(
          false,
          'فشل حذف بيانات الدوري (${leagueRes.statusCode}).',
        );
      }
      return CloudSyncResult(true, 'تم حذف بيانات السحابة بنجاح.');
    } catch (e, st) {
      logError('cloudDeleteAccount', e, st);
      return CloudSyncResult(false, 'تعذر الاتصال بالسحابة: $e');
    }
  }
}
