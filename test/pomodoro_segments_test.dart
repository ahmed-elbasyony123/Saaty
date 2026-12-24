import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';

void main() {
  group('pomodoroAttribution', () {
    test('a session that never switched keeps every minute on one subtask',
        () {
      final attribution = pomodoroAttribution(
        totalMinutes: 50,
        goalId: 'g1',
        milestoneId: 'm1',
      );

      expect(attribution.byGoal, {'g1': 50});
      expect(attribution.byMilestone, {'m1': 50});
    });

    test('each stretch goes to the subtask that was on screen for it', () {
      final attribution = pomodoroAttribution(
        totalMinutes: 50,
        goalId: 'g1',
        milestoneId: 'mB',
        segments: [
          PomodoroSegment(goalId: 'g1', milestoneId: 'mA', minutes: 10),
          PomodoroSegment(goalId: 'g1', milestoneId: 'mB', minutes: 40),
        ],
      );

      expect(attribution.byMilestone, {'mA': 10, 'mB': 40});
      expect(attribution.byGoal, {'g1': 50});
    });

    test('minutes no stretch claims fall to the subtask on screen', () {
      final attribution = pomodoroAttribution(
        totalMinutes: 50,
        goalId: 'g1',
        milestoneId: 'mB',
        segments: [
          PomodoroSegment(goalId: 'g1', milestoneId: 'mA', minutes: 10),
        ],
      );

      expect(attribution.byMilestone, {'mA': 10, 'mB': 40});
    });

    test('switching to a subtask of another goal credits both goals', () {
      final attribution = pomodoroAttribution(
        totalMinutes: 50,
        goalId: 'g2',
        milestoneId: 'm2',
        segments: [
          PomodoroSegment(goalId: 'g1', milestoneId: 'm1', minutes: 20),
          PomodoroSegment(goalId: 'g2', milestoneId: 'm2', minutes: 30),
        ],
      );

      expect(attribution.byGoal, {'g1': 20, 'g2': 30});
      expect(attribution.byMilestone, {'m1': 20, 'm2': 30});
    });

    test('a session with no goal and no split credits nothing', () {
      final attribution = pomodoroAttribution(totalMinutes: 25);

      expect(attribution.byGoal, isEmpty);
      expect(attribution.byMilestone, isEmpty);
    });

    test('a zero-minute stretch credits nothing', () {
      final attribution = pomodoroAttribution(
        totalMinutes: 25,
        goalId: 'g1',
        milestoneId: 'm1',
        segments: [
          PomodoroSegment(goalId: 'g1', milestoneId: 'm2', minutes: 0),
        ],
      );

      expect(attribution.byMilestone, {'m1': 25});
    });
  });

  group('PomodoroSession segments', () {
    test('the split survives the database map', () {
      final session = PomodoroSession(
        id: 'p1',
        date: '2026-12-24',
        startedAt: 0,
        durationMinutes: 50,
        goalId: 'g1',
        milestoneId: 'mB',
        segments: [
          PomodoroSegment(goalId: 'g1', milestoneId: 'mA', minutes: 10),
          PomodoroSegment(goalId: 'g1', milestoneId: 'mB', minutes: 40),
        ],
      );

      final restored = PomodoroSession.fromDbMap(session.toDbMap());

      expect(restored.segments.map((s) => s.milestoneId), ['mA', 'mB']);
      expect(restored.segments.map((s) => s.minutes), [10, 40]);
      expect(restored.goalId, 'g1');
      expect(restored.durationMinutes, 50);
    });

    test('a row without segments reads back as an unsplit session', () {
      final restored = PomodoroSession.fromDbMap({
        'id': 'p1',
        'date': '2026-12-24',
        'started_at': 0,
        'duration_minutes': 25,
        'task_text': '',
      });

      expect(restored.segments, isEmpty);
      expect(restored.durationMinutes, 25);
    });

    test('unreadable segment JSON never costs the session', () {
      final restored = PomodoroSession.fromDbMap({
        'id': 'p1',
        'date': '2026-12-24',
        'started_at': 0,
        'duration_minutes': 25,
        'task_text': '',
        'segments_json': 'not json at all',
      });

      expect(restored.segments, isEmpty);
    });

    test('a restored session keeps its split from the plain list', () {
      final segments = decodePomodoroSegments([
        {'goal_id': 'g1', 'milestone_id': 'mA', 'minutes': 10},
        {'goal_id': 'g1', 'milestone_id': 'mB', 'minutes': 40},
      ]);

      expect(segments.map((s) => s.minutes), [10, 40]);
    });
  });
}
