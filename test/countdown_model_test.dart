import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';

void main() {
  test('a countdown round-trips through the database map', () {
    final countdown = Countdown(
      id: 'c1',
      title: 'امتحان الفسيولوجي',
      date: '2027-01-14',
      emoji: '📚',
      position: 2,
      updatedAt: 1000,
    );
    final back = Countdown.fromDbMap(countdown.toDbMap());
    expect(back.id, 'c1');
    expect(back.title, 'امتحان الفسيولوجي');
    expect(back.date, '2027-01-14');
    expect(back.emoji, '📚');
    expect(back.position, 2);
    expect(back.updatedAt, 1000);
    expect(back.deletedAt, isNull);
    expect(back.isDeleted, isFalse);
  });

  test('an emoji of null survives the round trip as null', () {
    final countdown = Countdown(id: 'c2', title: 'سفر', date: '2027-03-01');
    final back = Countdown.fromDbMap(countdown.toDbMap());
    expect(back.emoji, isNull);
    expect(back.toDbMap()['emoji'], isNull);
  });

  test('the tombstone fields travel, and a tombstone is not shown', () {
    final tombstone = Countdown(
      id: 'c3',
      title: 'تسليم',
      date: '2027-02-02',
      updatedAt: 5000,
      deletedAt: 5000,
    );
    final back = Countdown.fromDbMap(tombstone.toDbMap());
    expect(back.isDeleted, isTrue);
    expect(back.deletedAt, 5000);
    expect(back.updatedAt, 5000);
    expect(sortCountdownsForDisplay([tombstone]), isEmpty);
  });

  test('copyWith keeps the fields it is not given', () {
    final countdown = Countdown(
      id: 'c4',
      title: 'قديم',
      date: '2027-05-05',
      emoji: '🎯',
      position: 1,
      updatedAt: 10,
    );
    final edited = countdown.copyWith(title: 'جديد', updatedAt: 20);
    expect(edited.id, 'c4');
    expect(edited.title, 'جديد');
    expect(edited.emoji, '🎯');
    expect(edited.position, 1);
    expect(edited.date, '2027-05-05');
    expect(edited.updatedAt, 20);
    expect(edited.copyWith(clearEmoji: true).emoji, isNull);
  });

  test('the cloud row carries the user id and the same fields', () {
    final countdown = Countdown(
      id: 'c5',
      title: 'رحلة',
      date: '2027-07-07',
      updatedAt: 77,
    );
    final row = countdown.toCloudJson(userId: 'user_1');
    expect(row['user_id'], 'user_1');
    expect(row['title'], 'رحلة');
    expect(row['date'], '2027-07-07');
    expect(row['updated_at'], 77);
    expect(Countdown.fromDbMap(row).date, '2027-07-07');
  });

  test('display order: soonest upcoming first, then the most recent past', () {
    final now = DateTime(2026, 12, 25, 9, 0);
    final items = [
      Countdown(id: 'far', title: 'بعيد', date: '2027-02-01'),
      Countdown(id: 'past-long', title: 'فات من زمان', date: '2026-11-01'),
      Countdown(id: 'today', title: 'النهاردة', date: '2026-12-25'),
      Countdown(id: 'tomorrow', title: 'بكرة', date: '2026-12-26'),
      Countdown(id: 'past-near', title: 'امبارح', date: '2026-12-24'),
    ];
    final ordered = sortCountdownsForDisplay(items, now: now).map((c) => c.id);
    expect(ordered, ['today', 'tomorrow', 'far', 'past-near', 'past-long']);
  });
}
