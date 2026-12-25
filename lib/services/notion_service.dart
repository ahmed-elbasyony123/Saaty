import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';

class NotionSyncResult {
  final bool ok;
  final String message;
  NotionSyncResult(this.ok, this.message);
}

class NotionService {
  static Future<NotionSyncResult> publishDayToNotion({
    required AppSettings settings,
    required String dateKey,
    required List<JournalEntry> entries,
  }) async {
    final token = settings.notionToken.trim();
    final dbId = settings.notionDatabaseId.trim();
    if (token.isEmpty || dbId.isEmpty) {
      return NotionSyncResult(
        false,
        'أضف Notion Integration Token ومعرّف الـ Database من الإعدادات أولاً.',
      );
    }

    final dayEntries = entries.where((e) => e.date == dateKey).toList()
      ..sort((a, b) => a.hour.compareTo(b.hour));
    if (dayEntries.isEmpty) {
      return NotionSyncResult(false, 'لا توجد ساعات مسجّلة اليوم لإرسالها.');
    }

    try {
      final children = dayEntries.map((e) {
        final moodPart =
            (e.mood != null && e.mood!.trim().isNotEmpty) ? ' ${e.mood}' : '';
        return {
          'object': 'block',
          'type': 'bulleted_list_item',
          'bulleted_list_item': {
            'rich_text': [
              {
                'type': 'text',
                'text': {
                  'content':
                      '${formatHourArabic(e.hour)} [${e.category}]$moodPart: ${e.text}',
                },
              },
            ],
          },
        };
      }).toList();

      final res = await http.post(
        Uri.parse('https://api.notion.com/v1/pages'),
        headers: {
          'Authorization': 'Bearer $token',
          'Notion-Version': '2022-06-28',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'parent': {'database_id': dbId},
          'properties': {
            'Name': {
              'title': [
                {
                  'text': {'content': 'جورنال ساعتي — $dateKey'},
                },
              ],
            },
          },
          'children': children,
        }),
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return NotionSyncResult(
          true,
          'تم إرسال ${dayEntries.length} ساعات إلى Notion بنجاح ✓',
        );
      }
      return NotionSyncResult(
        false,
        'فشل الإرسال إلى Notion (${res.statusCode}). تأكد من مشاركة الـ Database مع الـ Integration.',
      );
    } catch (e) {
      return NotionSyncResult(false, 'تعذر الاتصال بـ Notion: $e');
    }
  }
}
