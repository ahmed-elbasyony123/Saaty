import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../models/app_tabs.dart';
import '../../services/haptic_service.dart';
import '../../widgets/settings_section_card.dart';

/// Modular feature toggles.
///
/// Switching a module off hides its bottom tab and the parts of the app that
/// exist only to feed it: the Journal module also stops the hourly check-in
/// reminders and hides the hourly logging widgets on Home.
class FeaturesSection extends StatelessWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;

  const FeaturesSection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  Future<void> _setEnabled(SaatyTab tab, bool enabled) async {
    HapticService.select();
    final s = settings;
    await onSettingsChanged(
      switch (tab) {
        SaatyTab.journal => s.copyWith(journalEnabled: enabled),
        SaatyTab.insights => s.copyWith(insightsEnabled: enabled),
        SaatyTab.streaks => s.copyWith(streaksEnabled: enabled),
        SaatyTab.goals => s.copyWith(goalsEnabled: enabled),
        SaatyTab.eisenhower => s.copyWith(eisenhowerEnabled: enabled),
        SaatyTab.home => s,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = settings;
    return SettingsSectionCard(
      title: 'الميزات',
      icon: Icons.dashboard_customize_rounded,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'كل ميزة بتتحكم في تبويبها وفي اللي بيتغذى منها. اللي توقفه بيختفي من الشريط ومن الشاشات المرتبطة بيه.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(SaatyTab.journal.icon),
                title: const Text('اليوميات والتسجيل بالساعة'),
                subtitle: const Text(
                  'لو مقفولة: تذكير التسجيل كل ساعة يتوقف، ويختفي تبويب الجورنال وويدجت تسجيل الساعات في الرئيسية.',
                ),
                value: s.journalEnabled,
                onChanged: (v) => _setEnabled(SaatyTab.journal, v),
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(SaatyTab.insights.icon),
                title: const Text('الإحصائيات والتحليلات'),
                subtitle: const Text('لو مقفولة: يختفي تبويب الإحصائيات.'),
                value: s.insightsEnabled,
                onChanged: (v) => _setEnabled(SaatyTab.insights, v),
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(SaatyTab.streaks.icon),
                title: const Text('السلسلة والإنجازات'),
                subtitle: const Text(
                  'لو مقفولة: يختفي تبويب السلسلة (الدوري والكويستات).',
                ),
                value: s.streaksEnabled,
                onChanged: (v) => _setEnabled(SaatyTab.streaks, v),
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.repeat_rounded),
                title: const Text('متتبع العادات'),
                subtitle: const Text(
                  'لو مقفولة: يختفي تبويب العادات من شاشة السلسلة. العادات المسجّلة تفضل محفوظة.',
                ),
                value: s.habitsEnabled,
                onChanged: (v) async {
                  HapticService.select();
                  await onSettingsChanged(s.copyWith(habitsEnabled: v));
                },
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(SaatyTab.goals.icon),
                title: const Text('الأهداف'),
                subtitle: const Text('لو مقفولة: يختفي تبويب الأهداف.'),
                value: s.goalsEnabled,
                onChanged: (v) => _setEnabled(SaatyTab.goals, v),
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(SaatyTab.eisenhower.icon),
                title: const Text('مصفوفة أيزنهاور (عاجل / مهم)'),
                subtitle: const Text(
                  'مغلقة افتراضياً — فعّلها لإظهار تبويب أيزنهاور وتنظيم مهامك حسب الأهمية والاستعجال.',
                ),
                value: s.eisenhowerEnabled,
                onChanged: (v) => _setEnabled(SaatyTab.eisenhower, v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
