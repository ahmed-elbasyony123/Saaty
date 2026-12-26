import 'package:flutter/material.dart';

import 'app_models.dart';

/// The primary destinations of the app shell.
///
/// The enum index is the stable tab id kept in `AppSessionState.tabIndex` and
/// handed to `AppController.setTab`, so a reordered or trimmed bar still
/// addresses the same screen by number.
enum SaatyTab { home, journal, streaks, insights, goals, eisenhower }

extension SaatyTabInfo on SaatyTab {
  String get id => name;

  String get label => switch (this) {
    SaatyTab.home => 'الرئيسية',
    SaatyTab.journal => 'الجورنال',
    SaatyTab.streaks => 'السلسلة',
    SaatyTab.insights => 'الإحصائيات',
    SaatyTab.goals => 'الأهداف',
    SaatyTab.eisenhower => 'أيزنهاور',
  };

  String get description => switch (this) {
    SaatyTab.home => 'نظرة سريعة على اليوم والمؤقت',
    SaatyTab.journal => 'تسجيل الساعات والملاحظات',
    SaatyTab.streaks => 'السلسلة والدوري والكويستات',
    SaatyTab.insights => 'التحليلات والرسوم البيانية',
    SaatyTab.goals => 'أهدافك ومهامك الفرعية',
    SaatyTab.eisenhower => 'مصفوفة الأولويات (عاجل ومهم)',
  };

  IconData get icon => switch (this) {
    SaatyTab.home => Icons.home_outlined,
    SaatyTab.journal => Icons.menu_book_outlined,
    SaatyTab.streaks => Icons.local_fire_department_outlined,
    SaatyTab.insights => Icons.bar_chart_outlined,
    SaatyTab.goals => Icons.flag_outlined,
    SaatyTab.eisenhower => Icons.grid_view_outlined,
  };

  IconData get selectedIcon => switch (this) {
    SaatyTab.home => Icons.home,
    SaatyTab.journal => Icons.menu_book,
    SaatyTab.streaks => Icons.local_fire_department_rounded,
    SaatyTab.insights => Icons.bar_chart_rounded,
    SaatyTab.goals => Icons.flag,
    SaatyTab.eisenhower => Icons.grid_view_rounded,
  };

  /// Home anchors the bar: it can never be hidden or moved.
  bool get isPinned => this == SaatyTab.home;

  /// The feature toggle that owns this destination. Home is always on.
  bool isEnabled(AppSettings settings) => switch (this) {
    SaatyTab.home => true,
    SaatyTab.journal => settings.journalEnabled,
    SaatyTab.streaks => settings.streaksEnabled,
    SaatyTab.insights => settings.insightsEnabled,
    SaatyTab.goals => settings.goalsEnabled,
    SaatyTab.eisenhower => settings.eisenhowerEnabled,
  };
}

/// Pure resolution of the bottom-tab bar from the saved settings.
///
/// Two independent things shrink the bar: a module switched off in the feature
/// toggles removes its tab, and a tab the user hid removes only the tab.
class BottomTabLayout {
  const BottomTabLayout._();

  static SaatyTab? byId(String id) {
    for (final tab in SaatyTab.values) {
      if (tab.id == id) return tab;
    }
    return null;
  }

  /// Every tab the feature toggles keep alive, in the saved order, Home first.
  ///
  /// Ids in [AppSettings.bottomTabOrder] that no longer exist (or whose module
  /// is off) are skipped, and any tab missing from the saved order keeps its
  /// canonical position at the end.
  static List<SaatyTab> ordered(AppSettings settings) {
    final seen = <SaatyTab>{};
    final result = <SaatyTab>[];
    for (final raw in settings.bottomTabOrder) {
      final tab = byId(raw);
      if (tab != null && tab.isEnabled(settings) && seen.add(tab)) {
        result.add(tab);
      }
    }
    for (final tab in SaatyTab.values) {
      if (tab.isEnabled(settings) && seen.add(tab)) result.add(tab);
    }
    return [
      SaatyTab.home,
      for (final tab in result)
        if (!tab.isPinned) tab,
    ];
  }

  /// The destinations the bar actually shows: [ordered] minus hidden tabs.
  static List<SaatyTab> visible(AppSettings settings) => [
    for (final tab in ordered(settings))
      if (tab.isPinned || !settings.hiddenBottomTabs.contains(tab.id)) tab,
  ];

  static bool isVisible(AppSettings settings, SaatyTab tab) =>
      visible(settings).contains(tab);

  /// Position of [tabId] on the visible bar, or null when it is not shown.
  static int? visibleIndexOf(AppSettings settings, int tabId) {
    final index = visible(settings).indexWhere((tab) => tab.index == tabId);
    return index < 0 ? null : index;
  }

  /// The tab the shell renders for [tabId]: itself while it is on the bar,
  /// otherwise Home, so hiding the selected tab can never blank the shell.
  static SaatyTab effective(AppSettings settings, int tabId) {
    for (final tab in visible(settings)) {
      if (tab.index == tabId) return tab;
    }
    return SaatyTab.home;
  }

  /// Saved hidden-tab list after showing or hiding [tab]. Home is pinned.
  static List<String> withVisibility(
    AppSettings settings,
    SaatyTab tab,
    bool visible,
  ) {
    final hidden = [
      for (final id in settings.hiddenBottomTabs)
        if (id != tab.id) id,
    ];
    if (!visible && !tab.isPinned) hidden.add(tab.id);
    return hidden;
  }

  /// Saved tab order after moving a row inside the reorderable list of the
  /// modules that are switched on. Indices address [ordered] minus Home, so
  /// Home keeps the first slot. Modules switched off keep their canonical
  /// position after the ordered ones.
  static List<String> moved(AppSettings settings, int oldIndex, int newIndex) {
    final movable = [
      for (final tab in ordered(settings))
        if (!tab.isPinned) tab,
    ];
    if (oldIndex < 0 ||
        oldIndex >= movable.length ||
        newIndex < 0 ||
        newIndex >= movable.length) {
      return ordered(settings).map((tab) => tab.id).toList();
    }
    final moved = movable.removeAt(oldIndex);
    movable.insert(newIndex, moved);
    final orderedIds = [
      SaatyTab.home.id,
      ...movable.map((tab) => tab.id),
    ];
    for (final tab in SaatyTab.values) {
      if (!orderedIds.contains(tab.id)) orderedIds.add(tab.id);
    }
    return orderedIds;
  }

  /// [moved] with the raw indices the older `onReorder` callback reports.
  ///
  /// `onReorder` still counts the row being lifted out when it reports where
  /// the drop landed, so a downward move has to lose one. `onReorderItem` did
  /// that adjustment itself — which is why the widget uses the older callback
  /// and this helper: the repo's declared Flutter floor does not have
  /// `onReorderItem`, and the floor is a promise to whoever builds this repo
  /// (#109).
  static List<String> movedFromReorder(
    AppSettings settings,
    int oldIndex,
    int rawNewIndex,
  ) => moved(
    settings,
    oldIndex,
    rawNewIndex > oldIndex ? rawNewIndex - 1 : rawNewIndex,
  );
}
