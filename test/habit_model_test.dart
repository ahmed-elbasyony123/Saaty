import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';

/// The habit models are the contract the tables, the sync and the week view all
/// share (#103).
void main() {
  test('a habit round-trips through its row map', () {
    final habit = Habit(
      id: 'h1',
      name: 'رياضة',
      emoji: '🏃',
      targetPerWeek: 3,
      position: 2,
      updatedAt: 1000,
    );

    final back = Habit.fromDbMap(habit.toDbMap());
    expect(back.id, 'h1');
    expect(back.name, 'رياضة');
    expect(back.emoji, '🏃');
    expect(back.targetPerWeek, 3);
    expect(back.position, 2);
    expect(back.updatedAt, 1000);
    expect(back.isActive, isTrue);
  });

  test('the weekly target is clamped to 1..7', () {
    expect(Habit(id: 'h', name: 'x', targetPerWeek: 0).targetPerWeek, 1);
    expect(Habit(id: 'h', name: 'x', targetPerWeek: 9).targetPerWeek, 7);
  });

  test('archiving hides a habit without deleting it', () {
    final habit = Habit(id: 'h1', name: 'قراءة');
    final archived = habit.copyWith(archivedAt: 1234);

    expect(archived.isArchived, isTrue);
    expect(archived.isActive, isFalse);
    expect(archived.isDeleted, isFalse);
    expect(archived.copyWith(clearArchivedAt: true).isActive, isTrue);
  });

  test('a tombstoned habit is deleted, and keeps the stamp that deleted it', () {
    final habit = Habit(id: 'h1', name: 'قراءة').copyWith(deletedAt: 99);
    expect(habit.isDeleted, isTrue);
    expect(habit.isActive, isFalse);
    expect(Habit.fromDbMap(habit.toDbMap()).deletedAt, 99);
  });

  test('the check-in id is the habit and the day, so one day is one row', () {
    final first = HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25');
    final second = HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25');

    expect(first.id, 'h1_2026-12-25');
    expect(first.id, second.id);
    expect(
      HabitCheckin.forDay(habitId: 'h1', date: '2026-12-26').id,
      isNot(first.id),
    );
    expect(HabitCheckin.fromDbMap(first.toDbMap()).date, '2026-12-25');
  });

  group('the week view', () {
    final habit = Habit(id: 'h1', name: 'رياضة', targetPerWeek: 3);

    test('is Monday-first, seven cells, today marked', () {
      // 2026-12-25 is a Friday.
      final week = buildHabitWeek(
        habit: habit,
        checkins: const [],
        now: DateTime(2026, 12, 25, 10),
      );

      expect(week.days, hasLength(7));
      expect(week.days.first.dateKey, '2026-12-21');
      expect(week.days.last.dateKey, '2026-12-27');
      expect(week.days.first.isFuture, isFalse);
      expect(week.days[4].dateKey, '2026-12-25');
      expect(week.days[4].isToday, isTrue);
      expect(week.days.last.isFuture, isTrue);
    });

    test('counts only this week, only live rows', () {
      final week = buildHabitWeek(
        habit: habit,
        checkins: [
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-21'),
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-23'),
          // Outside the week.
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-14'),
          // Another habit's day.
          HabitCheckin.forDay(habitId: 'h2', date: '2026-12-24'),
          // An un-ticked day.
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25')
              .copyWith(deletedAt: 5),
        ],
        now: DateTime(2026, 12, 25, 10),
      );

      expect(week.doneCount, 2);
      expect(week.progressLabel, '2 من 3');
      expect(week.isMet, isFalse);
      expect(week.days[4].done, isFalse);
    });

    test('is met at the target-th tick, on any days of the week', () {
      final week = buildHabitWeek(
        habit: habit,
        checkins: [
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-21'),
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-22'),
          HabitCheckin.forDay(habitId: 'h1', date: '2026-12-25'),
        ],
        now: DateTime(2026, 12, 25, 10),
      );

      expect(week.isMet, isTrue);
      expect(week.isMetToday, isTrue);
      expect(week.progressLabel, '3 من 3');
    });
  });
}
