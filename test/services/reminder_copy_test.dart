import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/reminder_copy.dart';

/// The deadline copy is the only part of the reminder the user actually reads,
/// so it is pinned: it has to name the goal, say how far it got and how much is
/// left (#99).
void main() {
  test('the deadline-day reminder names the goal, the percent and the hours', () {
    final message = goalDeadlineMessage(
      goalTitle: 'مذاكرة الفصل',
      percentDone: 40,
      hoursLeft: 6,
    );

    expect(message.title, contains('مذاكرة الفصل'));
    expect(message.title, contains('النهاردة'));
    expect(message.body, contains('40%'));
    expect(message.body, contains('6 ساعة'));
  });

  test('a goal with under an hour left says so instead of 0', () {
    final message = goalDeadlineMessage(
      goalTitle: 'هدف',
      percentDone: 96,
      hoursLeft: 0,
    );

    expect(message.body, contains('أقل من ساعة'));
  });

  test('a lead reminder says how many days are left', () {
    final three = goalDeadlineMessage(
      goalTitle: 'هدف',
      percentDone: 10,
      hoursLeft: 20,
      daysLeft: 3,
    );
    expect(three.title, contains('3 أيام'));

    final one = goalDeadlineMessage(
      goalTitle: 'هدف',
      percentDone: 10,
      hoursLeft: 20,
      daysLeft: 1,
    );
    expect(one.title, contains('يوم واحد'));
  });

  test('percent is clamped to a sane range', () {
    final message = goalDeadlineMessage(
      goalTitle: 'هدف',
      percentDone: 140,
      hoursLeft: 1,
    );

    expect(message.body, contains('100%'));
  });
}
