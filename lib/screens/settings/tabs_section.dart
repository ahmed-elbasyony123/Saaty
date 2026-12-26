import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../models/app_tabs.dart';
import '../../services/haptic_service.dart';
import '../../widgets/settings_section_card.dart';

/// Bottom-tab personalization: hide a tab, or drag the tabs into a new order.
///
/// Home is pinned: it keeps the first slot and has no visibility switch.
class TabsSection extends StatelessWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;

  const TabsSection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  Future<void> _setVisible(SaatyTab tab, bool visible) async {
    HapticService.select();
    await onSettingsChanged(
      settings.copyWith(
        hiddenBottomTabs: BottomTabLayout.withVisibility(
          settings,
          tab,
          visible,
        ),
      ),
    );
  }

  /// The list reports raw indices: `onReorder`, not `onReorderItem`.
  ///
  /// `onReorderItem` is the newer callback and it adjusts the drop index for
  /// the row being lifted out; it also does not exist at the Flutter floor
  /// pubspec declares, which broke this file for anyone building on that floor
  /// (#109). So the older callback is used and
  /// [BottomTabLayout.movedFromReorder] does the adjustment.
  Future<void> _reorder(int oldIndex, int rawNewIndex) async {
    HapticService.select();
    await onSettingsChanged(
      settings.copyWith(
        bottomTabOrder: BottomTabLayout.movedFromReorder(
          settings,
          oldIndex,
          rawNewIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final movable = [
      for (final tab in BottomTabLayout.ordered(settings))
        if (!tab.isPinned) tab,
    ];
    final switchedOff = [
      for (final tab in SaatyTab.values)
        if (!tab.isEnabled(settings) && tab != SaatyTab.eisenhower) tab,
    ];
    final showEisenhowerOptIn = !settings.eisenhowerEnabled;

    return SettingsSectionCard(
      title: 'التبويبات السفلية',
      icon: Icons.swap_vert_rounded,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'اسحب لإعادة الترتيب، واقفل أي تبويب لإخفائه. الرئيسية ثابتة في أول التبويبات.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(SaatyTab.home.selectedIcon, color: cs.primary, size: 22),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الرئيسية',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'مثبّتة في أول التبويبات',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.push_pin_rounded, size: 18, color: cs.outline),
                ],
              ),
              if (movable.isNotEmpty) ...[
                const Divider(height: 22),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: movable.length,
                  onReorder: _reorder,
                  itemBuilder: (context, index) {
                    final tab = movable[index];
                    final hidden = settings.hiddenBottomTabs.contains(tab.id);
                    return Padding(
                      key: ValueKey('settings-tab-row-${tab.id}'),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Icon(
                            hidden ? tab.icon : tab.selectedIcon,
                            color: hidden ? cs.outline : cs.primary,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tab.label,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: hidden ? cs.outline : null,
                                  ),
                                ),
                                Text(
                                  hidden ? 'مخفية من الشريط' : tab.description,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: !hidden,
                            onChanged: (v) => _setVisible(tab, v),
                          ),
                          ReorderableDragStartListener(
                            index: index,
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 4,
                              ),
                              child: Icon(
                                Icons.drag_handle_rounded,
                                color: cs.outline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              if (showEisenhowerOptIn) ...[
                const Divider(height: 22),
                Padding(
                  key: const ValueKey('settings-tab-row-eisenhower'),
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(
                        SaatyTab.eisenhower.icon,
                        color: cs.outline,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              SaatyTab.eisenhower.label,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: cs.outline,
                              ),
                            ),
                            Text(
                              'مغلقة افتراضياً — فعّلها لإظهار مصفوفة عاجل/مهم',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: false,
                        onChanged: (v) async {
                          if (!v) return;
                          HapticService.select();
                          await onSettingsChanged(
                            settings.copyWith(
                              eisenhowerEnabled: true,
                              hiddenBottomTabs: [
                                for (final id in settings.hiddenBottomTabs)
                                  if (id != SaatyTab.eisenhower.id) id,
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
              if (switchedOff.isNotEmpty) ...[
                const Divider(height: 22),
                for (final tab in switchedOff)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(tab.icon, color: cs.outline, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'تبويب ${tab.label} موقوف من الميزات',
                            style: TextStyle(fontSize: 12, color: cs.outline),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
