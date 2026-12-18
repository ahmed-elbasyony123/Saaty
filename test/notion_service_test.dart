import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/notion_service.dart';

JournalEntry _entry(DateTime day) => JournalEntry(
      id: 'e_${day.millisecondsSinceEpoch}',
      date: formatDateKey(day),
      hour: 9,
      text: 'عمل',
      category: 'عمل',
      mood: '😊',
    );

void main() {
  test('missing token or database id fails without network', () async {
    final res = await NotionService.publishDayToNotion(
      settings: AppSettings(),
      dateKey: '2026-01-20',
      entries: const [],
    );
    expect(res.ok, isFalse);
    expect(res.message, contains('Notion'));
  });

  test('empty day fails before calling Notion', () async {
    final settings = AppSettings(
      notionToken: 'secret_token',
      notionDatabaseId: 'db123',
    );
    final res = await NotionService.publishDayToNotion(
      settings: settings,
      dateKey: '2026-01-20',
      entries: [_entry(DateTime(2026, 1, 19))],
    );
    expect(res.ok, isFalse);
    expect(res.message, contains('لا توجد ساعات مسجّلة اليوم'));
  });
}
