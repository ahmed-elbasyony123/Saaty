import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_tabs.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/desktop/desktop_sidebar.dart';

const _tabs = [
  SaatyTab.home,
  SaatyTab.journal,
  SaatyTab.streaks,
  SaatyTab.insights,
  SaatyTab.goals,
];

Widget _host(
  Widget child, {
  double width = 1280,
  Brightness brightness = Brightness.dark,
}) {
  return MaterialApp(
    theme: buildDesktopTheme(brightness: brightness),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: SaatyPaletteScope(
        palette: SaatyPalette.of(brightness),
        metrics: SaatyMetrics.forWidth(width),
        child: Scaffold(
          body: Row(children: [Expanded(child: const SizedBox()), child]),
        ),
      ),
    ),
  );
}

DesktopSidebar _sidebar({
  double width = 1280,
  SaatyTab active = SaatyTab.home,
  ValueChanged<int>? onSelect,
  VoidCallback? onCheckin,
  VoidCallback? onSettings,
  VoidCallback? onLock,
  int? streakDays,
  String? syncLabel,
}) {
  return DesktopSidebar(
    tabs: _tabs,
    activeTab: active,
    metrics: SaatyMetrics.forWidth(width),
    onSelectTab: onSelect ?? (_) {},
    onQuickCheckin: onCheckin,
    onOpenSettings: onSettings,
    onLock: onLock,
    streakDays: streakDays,
    syncLabel: syncLabel,
  );
}

void main() {
  testWidgets('expanded it is 224 px wide and shows every label',
      (tester) async {
    await tester.pumpWidget(_host(_sidebar()));

    final box = tester.getSize(find.byType(DesktopSidebar));
    expect(box.width, SaatyMetrics.sidebarExpandedWidth + SaatyMetrics.sidebarInset);
    for (final tab in _tabs) {
      expect(find.text(tab.label), findsOneWidget);
    }
    expect(find.text('الأقسام'), findsOneWidget);
    expect(find.text('نسخة سطح المكتب'), findsOneWidget);
  });

  testWidgets('below 980 px it collapses to a 68 px icon rail with no labels',
      (tester) async {
    await tester.pumpWidget(_host(_sidebar(width: 900), width: 900));

    expect(tester.getSize(find.byType(DesktopSidebar)).width,
        SaatyMetrics.sidebarCollapsedWidth + SaatyMetrics.sidebarInset);
    for (final tab in _tabs) {
      expect(find.text(tab.label), findsNothing);
      // The active destination draws its filled icon even in the icon rail.
      expect(
        find.byIcon(tab == SaatyTab.home ? tab.selectedIcon : tab.icon),
        findsOneWidget,
      );
    }
    expect(find.text('الأقسام'), findsNothing);
    expect(find.text('نسخة سطح المكتب'), findsNothing);
  });

  testWidgets('at 1280 px it is expanded, which is the bug the screenshot showed',
      (tester) async {
    await tester.pumpWidget(_host(_sidebar(width: 1280), width: 1280));
    expect(tester.getSize(find.byType(DesktopSidebar)).width,
        SaatyMetrics.sidebarExpandedWidth + SaatyMetrics.sidebarInset);
    expect(find.text('الرئيسية'), findsOneWidget);
  });

  testWidgets('tapping a destination reports its tab index', (tester) async {
    final tapped = <int>[];
    await tester.pumpWidget(_host(_sidebar(onSelect: tapped.add)));

    await tester.tap(find.text('الجورنال'));
    await tester.tap(find.text('الأهداف'));
    await tester.pump();

    expect(tapped, [SaatyTab.journal.index, SaatyTab.goals.index]);
  });

  testWidgets('the active destination is marked and the others are not',
      (tester) async {
    await tester.pumpWidget(_host(_sidebar(active: SaatyTab.insights)));

    // The selected tab draws its filled icon, the rest draw their outline.
    expect(find.byIcon(SaatyTab.insights.selectedIcon), findsOneWidget);
    expect(find.byIcon(SaatyTab.insights.icon), findsNothing);
    expect(find.byIcon(SaatyTab.home.icon), findsOneWidget);
  });

  testWidgets('the utility cluster calls back and hides what it is not given',
      (tester) async {
    var checkin = 0;
    var settings = 0;
    var lock = 0;

    await tester.pumpWidget(_host(_sidebar()));
    expect(find.byIcon(Icons.add_circle_outline), findsNothing);
    expect(find.byIcon(Icons.lock_outline), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);

    await tester.pumpWidget(_host(_sidebar(
      onCheckin: () => checkin++,
      onSettings: () => settings++,
      onLock: () => lock++,
    )));
    await tester.pump();

    await tester.tap(find.text('تسجيل سريع'));
    await tester.tap(find.text('قفل الآن'));
    await tester.pump();

    expect(checkin, 1);
    expect(lock, 1);
    expect(settings, 0);
  });

  testWidgets('settings is a pinned destination above the version line',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(_host(_sidebar(onSettings: () => opened++)));

    final settings = tester.getRect(find.text('الإعدادات'));
    final version = tester.getRect(find.text('نسخة سطح المكتب'));
    expect(settings.top, lessThan(version.top));
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);

    await tester.tap(find.text('الإعدادات'));
    await tester.pump();
    expect(opened, 1);
  });

  testWidgets('the footer carries the sync line when there is one',
      (tester) async {
    await tester.pumpWidget(_host(_sidebar(syncLabel: 'المزامنة متوقفة')));
    expect(find.text('المزامنة متوقفة'), findsOneWidget);
  });

  testWidgets('light theme paints the sidebar from the light tokens',
      (tester) async {
    await tester.pumpWidget(
      _host(_sidebar(), brightness: Brightness.light),
    );
    final panel = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(DesktopSidebar),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect((panel.decoration as BoxDecoration).color, SaatyPalette.light.sidebar);
  });
}
