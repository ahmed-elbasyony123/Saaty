import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';

/// The subtask priority (#100): the round trip a stored or synced row makes,
/// and the order the timer's picker reads it in.
void main() {
  GoalMilestone milestone({String id = 'm1', int? priority}) => GoalMilestone(
        id: id,
        goalId: 'g1',
        text: id,
        priority: priority,
      );

  group('priority round trip', () {
    test('toDbMap always emits the key, so a re-save clears a stale rank', () {
      expect(milestone(priority: 2).toDbMap().containsKey('priority'), isTrue);
      expect(milestone().toDbMap().containsKey('priority'), isTrue);
      expect(milestone().toDbMap()['priority'], isNull);
      expect(milestone(priority: 2).toDbMap()['priority'], 2);
    });

    test('fromDbMap reads null as null and 4 as 4', () {
      final cleared = GoalMilestone.fromDbMap({
        'id': 'm1',
        'goal_id': 'g1',
        'text': 'أ',
        'done': 0,
        'spent_minutes': 0,
        'priority': null,
      });
      expect(cleared.priority, isNull);

      final p4 = GoalMilestone.fromDbMap({
        'id': 'm1',
        'goal_id': 'g1',
        'text': 'أ',
        'done': 0,
        'spent_minutes': 0,
        'priority': 4,
      });
      expect(p4.priority, 4);
    });

    test('a row written before v12 reads as no priority, not P3', () {
      final old = GoalMilestone.fromDbMap({
        'id': 'm1',
        'goal_id': 'g1',
        'text': 'أ',
        'done': 0,
        'spent_minutes': 0,
      });
      expect(old.priority, isNull);
    });

    test('copyWith sets, keeps and clears the rank', () {
      expect(milestone().copyWith(priority: 3).priority, 3);
      expect(milestone(priority: 1).copyWith(text: 'ب').priority, 1);
      expect(milestone(priority: 1).copyWith(clearPriority: true).priority,
          isNull);
      // clearPriority wins over a value passed in the same call.
      expect(
        milestone(priority: 1).copyWith(priority: 2, clearPriority: true).priority,
        isNull,
      );
    });

    test('the stored priority survives a db map round trip', () {
      for (final rank in <int?>[null, 1, 2, 3, 4]) {
        expect(
          GoalMilestone.fromDbMap(milestone(priority: rank).toDbMap()).priority,
          rank,
        );
      }
    });
  });

  group('the picker order', () {
    test('priority ascending, no priority last, position as tie-break', () {
      // The list arrives in stored position order, so index is the tie-break.
      final ordered = sortMilestonesByPriority([
        milestone(id: 'none-a'),
        milestone(id: 'p3', priority: 3),
        milestone(id: 'p1-a', priority: 1),
        milestone(id: 'none-b'),
        milestone(id: 'p1-b', priority: 1),
        milestone(id: 'p2', priority: 2),
        milestone(id: 'p4', priority: 4),
      ]);

      expect(ordered.map((m) => m.id), [
        'p1-a',
        'p1-b',
        'p2',
        'p3',
        'p4',
        'none-a',
        'none-b',
      ]);
    });

    test('an out-of-range value sorts with the unranked, not ahead of P1', () {
      final ordered = sortMilestonesByPriority([
        milestone(id: 'bogus', priority: 0),
        milestone(id: 'p2', priority: 2),
      ]);
      expect(ordered.map((m) => m.id), ['p2', 'bogus']);
      expect(milestonePriorityRank(0), 5);
      expect(milestonePriorityRank(9), 5);
      expect(milestonePriorityRank(null), 5);
      expect(milestonePriorityRank(1), 1);
    });

    test('the sort is stable and leaves the input list alone', () {
      final input = [
        milestone(id: 'b', priority: 2),
        milestone(id: 'a', priority: 2),
        milestone(id: 'c', priority: 2),
      ];
      final ordered = sortMilestonesByPriority(input);

      expect(ordered.map((m) => m.id), ['b', 'a', 'c']);
      expect(input.map((m) => m.id), ['b', 'a', 'c']);
    });

    test('an empty or single-item list is returned unchanged', () {
      expect(sortMilestonesByPriority(const []), isEmpty);
      expect(
        sortMilestonesByPriority([milestone(id: 'only', priority: 4)])
            .single
            .id,
        'only',
      );
    });
  });
}
