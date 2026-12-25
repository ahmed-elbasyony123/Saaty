import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';

/// The three fields a quick-add line can set on a subtask (#104), and the rule
/// object they travel in. The rule itself is #102's RecurrenceRule; its own
/// behaviour is covered by recurrence_service_test.dart, so the stand-in type
/// #104 shipped no longer has a group here.
void main() {
  GoalMilestone milestone({
    String? dueDate,
    String? dueTime,
    RecurrenceRule? recurrence,
  }) =>
      GoalMilestone(
        id: 'm1',
        goalId: 'g1',
        text: 'مراجعة الفصل',
        dueDate: dueDate,
        dueTime: dueTime,
        recurrence: recurrence,
      );

  group('GoalMilestone round trip', () {
    test('the keys are always emitted, so a clear really clears', () {
      final map = milestone().toDbMap();
      expect(map.containsKey('due_date'), isTrue);
      expect(map.containsKey('due_time'), isTrue);
      expect(map.containsKey('recurrence'), isTrue);
      expect(map['due_date'], isNull);
      expect(map['due_time'], isNull);
      expect(map['recurrence'], isNull);
    });

    test('date, time and rule survive a db map round trip', () {
      final rule = RecurrenceRule.weekly([DateTime.saturday]);
      final stored = milestone(
        dueDate: '2026-12-26',
        dueTime: '17:00',
        recurrence: rule,
      ).toDbMap();

      final read = GoalMilestone.fromDbMap(stored);
      expect(read.dueDate, '2026-12-26');
      expect(read.dueTime, '17:00');
      expect(read.recurrence, rule);
    });

    test('a row written before the quick add reads with no schedule', () {
      final read = GoalMilestone.fromDbMap({
        'id': 'm1',
        'goal_id': 'g1',
        'text': 'قديمة',
        'done': 0,
        'spent_minutes': 0,
      });
      expect(read.dueDate, isNull);
      expect(read.dueTime, isNull);
      expect(read.recurrence, isNull);
    });

    test('copyWith sets, keeps and clears each field', () {
      final base = milestone(
        dueDate: '2026-12-26',
        dueTime: '17:00',
        recurrence: RecurrenceRule.daily,
      );

      expect(base.copyWith(text: 'تاني').dueDate, '2026-12-26');
      expect(base.copyWith(dueTime: '09:00').dueTime, '09:00');
      expect(base.copyWith(clearDueDate: true).dueDate, isNull);
      expect(base.copyWith(clearDueTime: true).dueTime, isNull);
      expect(base.copyWith(clearRecurrence: true).recurrence, isNull);
    });
  });

}
