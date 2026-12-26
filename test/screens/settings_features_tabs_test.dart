import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/models/app_tabs.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/settings/features_section.dart';
import 'package:saaty_journal/screens/settings/tabs_section.dart';

/// Widget-level checks for the modular feature toggles and the bottom-tab
/// personalization, the two new settings surfaces of #47.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<AppSettings> changes;

  setUp(() {
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.android(),
    );
    changes = [];
  });

  tearDown(AppDependencies.resetForTest);

  Future<void> pumpSection(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))),
    );
    await tester.pumpAndSettle();
  }

  group('FeaturesSection', () {
    testWidgets('switching the Journal module off reports it', (tester) async {
      await pumpSection(
        tester,
        FeaturesSection(
          settings: AppSettings(),
          onSettingsChanged: (value) async => changes.add(value),
        ),
      );

      await tester.tap(find.text('اليوميات والتسجيل بالساعة'));
      await tester.pumpAndSettle();

      expect(changes, hasLength(1));
      expect(changes.single.journalEnabled, isFalse);
      // The tab bar follows the toggle immediately.
      expect(
        BottomTabLayout.isVisible(changes.single, SaatyTab.journal),
        isFalse,
      );
    });

    testWidgets('every module has its own toggle', (tester) async {
      await pumpSection(
        tester,
        FeaturesSection(
          settings: AppSettings(),
          onSettingsChanged: (value) async => changes.add(value),
        ),
      );

      // #103 added habits, and Eisenhower Matrix adds a sixth opt-in toggle.
      expect(find.byType(SwitchListTile), findsNWidgets(6));

      await tester.tap(find.text('الأهداف'));
      await tester.pumpAndSettle();
      expect(changes.single.goalsEnabled, isFalse);

      // The habits switch is its own: it writes habitsEnabled and leaves the
      // other modules alone.
      expect(find.text('متتبع العادات'), findsOneWidget);
      await tester.tap(find.text('متتبع العادات'));
      await tester.pumpAndSettle();
      // The section is stateless: each tile writes its own field from the
      // settings it was handed, so only habitsEnabled is asserted here.
      expect(changes.last.habitsEnabled, isFalse);
    });
  });

  group('TabsSection', () {
    testWidgets('Home is pinned and has no visibility switch', (tester) async {
      await pumpSection(
        tester,
        TabsSection(
          settings: AppSettings(),
          onSettingsChanged: (value) async => changes.add(value),
        ),
      );

      expect(find.text('مثبّتة في أول التبويبات'), findsOneWidget);
      // Four movable tabs + opt-in Eisenhower switch; Home is pinned.
      expect(find.byType(Switch), findsNWidgets(5));
    });

    testWidgets('hiding a tab reports the new hidden list', (tester) async {
      await pumpSection(
        tester,
        TabsSection(
          settings: AppSettings(),
          onSettingsChanged: (value) async => changes.add(value),
        ),
      );

      final journalRow = find.byKey(const ValueKey('settings-tab-row-journal'));
      await tester.tap(
        find.descendant(of: journalRow, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();

      expect(changes, hasLength(1));
      expect(changes.single.hiddenBottomTabs, ['journal']);
      expect(
        BottomTabLayout.visible(changes.single).contains(SaatyTab.journal),
        isFalse,
      );
    });

    testWidgets('a module switched off shows as switched off, not as a row', (
      tester,
    ) async {
      await pumpSection(
        tester,
        TabsSection(
          settings: AppSettings(insightsEnabled: false),
          onSettingsChanged: (value) async => changes.add(value),
        ),
      );

      expect(find.text('تبويب الإحصائيات موقوف من الميزات'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('settings-tab-row-insights')),
        findsNothing,
      );
      expect(find.byType(Switch), findsNWidgets(4));
    });

    testWidgets('opt-in Eisenhower row enables eisenhowerEnabled', (tester) async {
      await pumpSection(
        tester,
        TabsSection(
          settings: AppSettings(),
          onSettingsChanged: (value) async => changes.add(value),
        ),
      );
      final row = find.byKey(const ValueKey('settings-tab-row-eisenhower'));
      await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
      await tester.pumpAndSettle();

      expect(changes, hasLength(1));
      expect(changes.single.eisenhowerEnabled, isTrue);
      expect(
        BottomTabLayout.isVisible(changes.single, SaatyTab.eisenhower),
        isTrue,
      );
    });
  });
}
