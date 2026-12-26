import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/models/app_tabs.dart';

void main() {
  group('BottomTabLayout', () {
    test('defaults to the five tabs with Home first', () {
      final bar = BottomTabLayout.visible(AppSettings());
      expect(bar, [
        SaatyTab.home,
        SaatyTab.journal,
        SaatyTab.streaks,
        SaatyTab.insights,
        SaatyTab.goals,
      ]);
      expect(bar.first, SaatyTab.home);
      expect(bar.contains(SaatyTab.eisenhower), isFalse);
    });

    test('eisenhowerEnabled shows the Eisenhower Matrix tab', () {
      final settings = AppSettings(eisenhowerEnabled: true);
      final bar = BottomTabLayout.visible(settings);
      expect(bar.contains(SaatyTab.eisenhower), isTrue);
    });

    test('a module switched off removes its tab', () {
      final settings = AppSettings(
        journalEnabled: false,
        insightsEnabled: false,
      );
      final bar = BottomTabLayout.visible(settings);
      expect(bar, [SaatyTab.home, SaatyTab.streaks, SaatyTab.goals]);
      expect(BottomTabLayout.isVisible(settings, SaatyTab.journal), isFalse);
    });

    test('hiding a tab keeps it out of the bar but keeps Home pinned', () {
      final settings = AppSettings(hiddenBottomTabs: ['journal', 'home']);
      final bar = BottomTabLayout.visible(settings);
      expect(bar.contains(SaatyTab.journal), isFalse);
      expect(bar.first, SaatyTab.home);
      expect(bar.length, 4);
    });

    test('saved order is honoured and Home always leads', () {
      final settings = AppSettings(
        bottomTabOrder: const ['goals', 'home', 'journal'],
      );
      final bar = BottomTabLayout.visible(settings);
      expect(bar, [
        SaatyTab.home,
        SaatyTab.goals,
        SaatyTab.journal,
        SaatyTab.streaks,
        SaatyTab.insights,
      ]);
    });

    test('unknown or switched-off ids in the saved order are skipped', () {
      final settings = AppSettings(
        insightsEnabled: false,
        bottomTabOrder: const ['ghost', 'insights', 'goals'],
      );
      expect(BottomTabLayout.visible(settings), [
        SaatyTab.home,
        SaatyTab.goals,
        SaatyTab.journal,
        SaatyTab.streaks,
      ]);
    });

    test('effective() falls back to Home for a tab that is not shown', () {
      final settings = AppSettings(hiddenBottomTabs: ['journal']);
      expect(BottomTabLayout.effective(settings, SaatyTab.journal.index),
          SaatyTab.home);
      expect(BottomTabLayout.effective(settings, SaatyTab.goals.index),
          SaatyTab.goals);
      expect(BottomTabLayout.visibleIndexOf(settings, SaatyTab.journal.index),
          isNull);
    });

    test('withVisibility toggles one tab and never hides Home', () {
      final settings = AppSettings();
      final hidden = BottomTabLayout.withVisibility(
        settings,
        SaatyTab.insights,
        false,
      );
      expect(hidden, ['insights']);

      final shown = BottomTabLayout.withVisibility(
        settings.copyWith(hiddenBottomTabs: hidden),
        SaatyTab.insights,
        true,
      );
      expect(shown, isEmpty);

      final pinned = BottomTabLayout.withVisibility(
        settings,
        SaatyTab.home,
        false,
      );
      expect(pinned, isEmpty);
    });

    test('moved() reorders the movable tabs and keeps Home first', () {
      final settings = AppSettings();
      // Drag the first movable tab (journal) to the end of the movable list.
      final order = BottomTabLayout.moved(settings, 0, 3);
      expect(order, [
        'home',
        'streaks',
        'insights',
        'goals',
        'journal',
        'eisenhower',
      ]);
      expect(BottomTabLayout.visible(settings.copyWith(bottomTabOrder: order)),
          [
            SaatyTab.home,
            SaatyTab.streaks,
            SaatyTab.insights,
            SaatyTab.goals,
            SaatyTab.journal,
          ]);
    });

    test('moved() ignores out-of-range indices', () {
      final settings = AppSettings();
      expect(BottomTabLayout.moved(settings, 9, 0), [
        'home',
        'journal',
        'streaks',
        'insights',
        'goals',
      ]);
    });
  });

  group('AppSettings tab personalization', () {
    test('new fields default to everything on and the default order', () {
      final s = AppSettings();
      expect(s.journalEnabled, isTrue);
      expect(s.insightsEnabled, isTrue);
      expect(s.streaksEnabled, isTrue);
      expect(s.goalsEnabled, isTrue);
      expect(s.eisenhowerEnabled, isFalse);
      expect(s.bottomTabOrder, isEmpty);
      expect(s.hiddenBottomTabs, isEmpty);
    });

    test('round-trips through JSON', () {
      final s = AppSettings(
        journalEnabled: false,
        goalsEnabled: false,
        bottomTabOrder: const ['goals', 'home', 'journal', 'streaks', 'insights'],
        hiddenBottomTabs: const ['streaks'],
      );
      final decoded = AppSettings.fromJson(s.toJson());
      expect(decoded.journalEnabled, isFalse);
      expect(decoded.goalsEnabled, isFalse);
      expect(decoded.insightsEnabled, isTrue);
      expect(decoded.bottomTabOrder, s.bottomTabOrder);
      expect(decoded.hiddenBottomTabs, ['streaks']);
      expect(AppSettings.fromJson(AppSettings().toJson()).bottomTabOrder,
          isEmpty);
    });

    test('copyWith replaces only what it is given', () {
      final s = AppSettings();
      final updated = s.copyWith(hiddenBottomTabs: const ['journal']);
      expect(updated.hiddenBottomTabs, ['journal']);
      expect(updated.bottomTabOrder, isEmpty);
      expect(updated.journalEnabled, isTrue);
    });
  });

  test('movedFromReorder adjusts the raw index onReorder reports', () {
    final settings = AppSettings();
    // Dropping the first movable row below the last one: onReorder reports the
    // slot after the row it is next to, so 4 means "index 3 after removal".
    expect(
      BottomTabLayout.movedFromReorder(settings, 0, 4),
      BottomTabLayout.moved(settings, 0, 3),
    );
    // Upward moves need no adjustment: the lifted row is not counted below the
    // drop point.
    expect(
      BottomTabLayout.movedFromReorder(settings, 3, 0),
      BottomTabLayout.moved(settings, 3, 0),
    );
  });
}
