import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/eisenhower_screen.dart';
import 'package:saaty_journal/screens/goals_screen.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/journal_goals_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/swipe_reveal_delete.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SwipeRevealDelete', () {
    testWidgets(
      'swipe reveals delete without firing, tap delete fires once, tap row closes',
      (tester) async {
        var deleted = 0;
        final controller = SwipeRevealController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: SwipeRevealScope(
                  controller: controller,
                  child: Column(
                    children: [
                      SwipeRevealDelete(
                        itemId: 'a',
                        deleteButtonKey: const Key('del_a'),
                        onDelete: () => deleted++,
                        child: Container(
                          key: const Key('row_a'),
                          height: 60,
                          width: double.infinity,
                          color: Colors.white,
                          alignment: Alignment.center,
                          child: const Text('Row A'),
                        ),
                      ),
                      SwipeRevealDelete(
                        itemId: 'b',
                        deleteButtonKey: const Key('del_b'),
                        onDelete: () => deleted += 10,
                        child: Container(
                          key: const Key('row_b'),
                          height: 60,
                          width: double.infinity,
                          color: Colors.white,
                          alignment: Alignment.center,
                          child: const Text('Row B'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // Swipe right-to-left reveals delete button without deleting.
        await tester.drag(find.byKey(const Key('row_a')), const Offset(-120, 0));
        await tester.pumpAndSettle();
        expect(deleted, 0);
        expect(find.byKey(const Key('del_a')), findsOneWidget);

        // Opening row B automatically closes row A.
        await tester.drag(find.byKey(const Key('row_b')), const Offset(120, 0));
        await tester.pumpAndSettle();
        expect(deleted, 0);
        expect(find.byKey(const Key('del_b')), findsOneWidget);
        expect(find.byKey(const Key('del_a')), findsNothing);

        // Tapping the shifted row B closes it without deleting.
        await tester.tap(find.byKey(const Key('row_b')), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(deleted, 0);
        expect(find.byKey(const Key('del_b')), findsNothing);

        // Swipe left-to-right again and click the revealed delete button.
        await tester.drag(find.byKey(const Key('row_a')), const Offset(120, 0));
        await tester.pumpAndSettle();
        expect(deleted, 0);
        await tester.tap(find.byKey(const Key('del_a')));
        await tester.pumpAndSettle();
        expect(deleted, 1);
      },
    );
  });

  group('EisenhowerScreen TickTick 2x2, drag-and-drop & swipe delete', () {
    List<Goal> sampleGoals() => [
          Goal(
            id: 'g1',
            title: 'مشروع التخرج',
            category: 'دراسة',
            targetHours: 30,
            milestones: [
              GoalMilestone(
                id: 'm1',
                goalId: 'g1',
                text: 'تسليم الملخص',
                priority: 1,
              ),
              GoalMilestone(
                id: 'm2',
                goalId: 'g1',
                text: 'تنظيم المراجع',
                priority: 2,
                dueDate: '2027-01-15',
              ),
            ],
          ),
        ];

    for (final size in [const Size(1024, 768), const Size(1280, 800)]) {
      testWidgets(
        'renders symmetrical 2x2 boxes at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            MaterialApp(
              theme: buildDesktopTheme(brightness: Brightness.light),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: SaatyPaletteScope(
                  palette: SaatyPalette.light,
                  metrics: SaatyMetrics.forWidth(size.width),
                  child: Scaffold(
                    body: EisenhowerScreen(
                      goals: sampleGoals(),
                      now: DateTime(2026, 12, 26, 10, 0),
                      onToggleMilestone: (_, __, ___) {},
                      onSetMilestonePriority: (_, __, ___) {},
                      onDeleteMilestone: (_, __) {},
                      onFocusGoal: (_) {},
                      onAddForQuadrant: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final q1 = tester.getRect(
            find.byKey(const ValueKey('eisenhower-quadrant-doNow')),
          );
          final q2 = tester.getRect(
            find.byKey(const ValueKey('eisenhower-quadrant-schedule')),
          );
          final q3 = tester.getRect(
            find.byKey(const ValueKey('eisenhower-quadrant-delegate')),
          );
          final q4 = tester.getRect(
            find.byKey(const ValueKey('eisenhower-quadrant-eliminate')),
          );

          expect(q1.top, closeTo(q2.top, 0.5));
          expect(q3.top, closeTo(q4.top, 0.5));
          expect(q1.height, closeTo(q2.height, 0.5));
          expect(q3.height, closeTo(q4.height, 0.5));
          expect(q1.height, closeTo(q3.height, 0.5));
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'drag handle moves task between quadrants and swipe-then-click deletes it',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        (String, String, int?)? moved;
        (String, String)? deleted;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildDesktopTheme(brightness: Brightness.light),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: SaatyPaletteScope(
                palette: SaatyPalette.light,
                metrics: SaatyMetrics.forWidth(1280),
                child: Scaffold(
                  body: EisenhowerScreen(
                    goals: sampleGoals(),
                    now: DateTime(2026, 12, 26, 10, 0),
                    onToggleMilestone: (_, __, ___) {},
                    onSetMilestonePriority: (gId, mId, p) =>
                        moved = (gId, mId, p),
                    onDeleteMilestone: (gId, mId) => deleted = (gId, mId),
                    onFocusGoal: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final handleCenter = tester.getCenter(
          find.byKey(const Key('eisenhower_drag_g1_m1')),
        );
        final scheduleCenter = tester.getCenter(
          find.byKey(const ValueKey('eisenhower-quadrant-schedule')),
        );
        final gesture = await tester.startGesture(handleCenter);
        await tester.pump();
        await gesture.moveTo(scheduleCenter);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(moved, ('g1', 'm1', 2));

        // Swiping reveals delete button without deleting immediately.
        await tester.drag(find.text('تسليم الملخص'), const Offset(-120, 0));
        await tester.pumpAndSettle();
        expect(deleted, isNull);
        expect(find.byKey(const Key('eisenhower_delete_g1_m1')), findsOneWidget);

        await tester.tap(find.byKey(const Key('eisenhower_delete_g1_m1')));
        await tester.pumpAndSettle();
        expect(deleted, ('g1', 'm1'));
      },
    );
  });

  group('GoalsScreen swipe-then-click delete', () {
    testWidgets(
      'swipe on milestone and goal reveals delete without firing until clicked',
      (tester) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        String? deletedGoal;
        (String, String)? deletedMilestone;

        final goals = [
          Goal(
            id: 'g1',
            title: 'تعلم Flutter',
            category: 'دراسة',
            targetHours: 20,
            milestones: [
              GoalMilestone(id: 'm1', goalId: 'g1', text: 'بناء واجهة'),
            ],
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: GoalsScreen(
                goals: goals,
                onSaveGoal: (_) {},
                onDeleteGoal: (id) => deletedGoal = id,
                onDeleteMilestone: (gId, mId) => deletedMilestone = (gId, mId),
                onToggleMilestone: (_, __, ___) {},
                onAddHour: (_) {},
                onFocusGoal: (_) {},
                onReorderMilestones: (_, __, ___) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Swipe milestone -> reveals delete, does not delete yet.
        await tester.drag(find.text('بناء واجهة'), const Offset(-120, 0));
        await tester.pumpAndSettle();
        expect(deletedMilestone, isNull);
        expect(
          find.byKey(const Key('milestone_swipe_delete_g1_m1')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('milestone_swipe_delete_g1_m1')));
        await tester.pumpAndSettle();
        expect(deletedMilestone, ('g1', 'm1'));

        // Swipe goal card -> reveals delete, does not delete yet.
        await tester.drag(find.text('تعلم Flutter'), const Offset(-120, 0));
        await tester.pumpAndSettle();
        expect(deletedGoal, isNull);
        expect(find.byKey(const Key('goal_swipe_delete_g1')), findsOneWidget);

        await tester.tap(find.byKey(const Key('goal_swipe_delete_g1')));
        await tester.pumpAndSettle();
        expect(deletedGoal, 'g1');
      },
    );
  });

  group('JournalGoalsController deleteMilestone & restoreMilestone', () {
    test('removes milestone, clears active selection, emits undo, and restores',
        () async {
      final data = InMemoryAppDataStore();
      await data.upsertGoal(
        Goal(
          id: 'g1',
          title: 'Goal 1',
          category: 'عمل',
          targetHours: 10,
          milestones: [
            GoalMilestone(id: 'm1', goalId: 'g1', text: 'First'),
            GoalMilestone(id: 'm2', goalId: 'g1', text: 'Second'),
          ],
        ),
      );

      final state = AppSessionState()
        ..currentGoalId = 'g1'
        ..currentMilestoneId = 'm1';
      final snacks = <SnackBar>[];
      final controller = JournalGoalsController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.windows(),
          data: data,
          settings: InMemorySettingsStore(),
        ),
        state: state,
        hooks: SessionHooks(
          onChanged: () {},
          refreshWidgets: () async {},
          showSnack: (_) {},
          showSnackBar: snacks.add,
          scheduleCloudSync: () {},
          syncStreakRiskReminder: () async {},
          navigatorContext: () => null,
          updateSettings: (s) async => state.settings = s,
          rescheduleReminders: () async {},
        ),
      );

      await controller.reloadFromDatabase();
      await controller.deleteMilestone('g1', 'm1');

      expect(state.goals.single.milestones.map((m) => m.id), ['m2']);
      expect(state.currentMilestoneId, isNull);
      expect(snacks, hasLength(1));
      expect((snacks.single.content as Text).data, 'تم حذف المهمة');
      expect(snacks.single.action?.label, 'تراجع');

      await controller.restoreMilestone(
        'g1',
        GoalMilestone(id: 'm1', goalId: 'g1', text: 'First'),
        index: 0,
      );
      expect(state.goals.single.milestones.map((m) => m.id), ['m1', 'm2']);
    });
  });
}
