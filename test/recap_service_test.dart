import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/recap_service.dart';

JournalEntry _entry(DateTime day) => JournalEntry(
      id: 'e_${day.millisecondsSinceEpoch}',
      date: formatDateKey(day),
      hour: 9,
      text: 'عمل',
      category: 'عمل',
      mood: '😊',
    );

void main() {
  final now = DateTime(2026, 1, 20, 21);

  test('hoursToday counts only today entries', () {
    final entries = [
      _entry(now),
      _entry(now),
      _entry(now.subtract(const Duration(days: 1))),
    ];
    expect(RecapService.hoursToday(entries, now: now), 2);
    expect(RecapService.hoursToday(const [], now: now), 0);
  });

  test('body says no entries yet and no streak', () {
    final body = RecapService.buildBody(hoursToday: 0, streakDays: 0);
    expect(body, contains('لم تسجّل ساعات اليوم بعد'));
    expect(body, contains('ساعة إضافية'));
  });

  test('body mentions one hour and the streak', () {
    final body = RecapService.buildBody(hoursToday: 1, streakDays: 5);
    expect(body, contains('ساعة واحدة اليوم'));
    expect(body, contains('سلسلتك 5 يوم'));
  });

  test('body praises a full day of three or more hours', () {
    final body = RecapService.buildBody(hoursToday: 4, streakDays: 2);
    expect(body, contains('سجّلت 4 ساعات اليوم'));
    expect(body, contains('أحسنت'));
  });
}
