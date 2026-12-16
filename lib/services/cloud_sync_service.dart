import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import 'database_service.dart';
import 'security_service.dart';

class CloudSyncResult {
  final bool ok;
  final String message;
  CloudSyncResult(this.ok, this.message);
}

class CloudSyncService {
  static Future<CloudSyncResult> syncWithSupabase(AppSettings settings) async {
    final baseUrl = settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final anonKey = settings.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) {
      return CloudSyncResult(
        false,
        'أضف رابط Supabase والمفتاح (Anon Key) من الإعدادات أولاً.',
      );
    }

    try {
      final headers = {
        'apikey': anonKey,
        'Authorization': 'Bearer $anonKey',
        'Content-Type': 'application/json',
        'Prefer': 'resolution=merge-duplicates',
      };

      // 1. Push local journal entries
      final localEntries = await DatabaseService.instance.getAllEntries();
      if (localEntries.isNotEmpty) {
        final payload = localEntries.map((e) {
          final json = e.toCloudJson();
          if (settings.e2eeEnabled && settings.e2eePassphrase.trim().isNotEmpty) {
            json['text'] = SecurityService.encryptText(
              e.text,
              settings.e2eePassphrase,
            );
          }
          json['user_id'] = settings.syncUserId;
          return json;
        }).toList();

        final pushRes = await http.post(
          Uri.parse('$baseUrl/rest/v1/saaty_entries'),
          headers: headers,
          body: jsonEncode(payload),
        );
        if (pushRes.statusCode >= 300) {
          return CloudSyncResult(
            false,
            'فشل رفع السجلات (${pushRes.statusCode}). تأكد من تنفيذ ملف supabase_schema.sql.',
          );
        }
      }

      // 2. Pull remote entries and merge into local SQLite
      final pullRes = await http.get(
        Uri.parse(
          '$baseUrl/rest/v1/saaty_entries?user_id=eq.${Uri.encodeComponent(settings.syncUserId)}&select=*',
        ),
        headers: headers,
      );
      if (pullRes.statusCode == 200) {
        final remoteList = jsonDecode(pullRes.body) as List<dynamic>;
        for (final raw in remoteList) {
          final m = raw as Map<String, dynamic>;
          await DatabaseService.instance.upsertEntry(
            JournalEntry(
              id: m['id'] as String,
              date: m['date'] as String,
              hour: (m['hour'] as num).toInt(),
              text: settings.e2eeEnabled
                  ? SecurityService.decryptText(
                      m['text'] as String,
                      settings.e2eePassphrase,
                    )
                  : m['text'] as String,
              category: m['category'] as String? ?? 'عمل',
              mood: m['mood'] as String? ?? '😊',
              goalId: m['goal_id'] as String?,
              updatedAt: (m['updated_at'] as num?)?.toInt() ?? 0,
            ),
          );
        }
      }

      return CloudSyncResult(
        true,
        'تمت المزامنة السحابية بنجاح (${localEntries.length} سجل).',
      );
    } catch (e) {
      return CloudSyncResult(false, 'تعذر الاتصال بالسحابة: $e');
    }
  }
}
