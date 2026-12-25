import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../platform/desktop_shell.dart';
import '../../services/haptic_service.dart';
import '../../services/sound_service.dart';
import '../../widgets/desktop/desktop_shortcuts.dart';
import '../../widgets/settings_section_card.dart';
import 'mini_mode_style_cards.dart';

/// The Windows settings that are about the desktop itself: the tray, the
/// window, and the keys that drive them (#32).
///
/// Every row here is device-local. A tray preference on this PC says nothing
/// about the user's phone, so none of it is synced.
class DesktopSection extends StatelessWidget {
  const DesktopSection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.onRecenterWindow,
  });

  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;

  /// Puts the window back in the middle of the display. Null on mobile, where
  /// this section is never built.
  final Future<void> Function()? onRecenterWindow;

  /// The session lengths offered as one tap.
  static const List<int> sessionPresets = [25, 50, 90];

  @override
  Widget build(BuildContext context) {
    final s = settings;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionCard(
          title: 'النافذة وشريط النظام',
          icon: Icons.desktop_windows_outlined,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                  child: MiniModeStyleCards(
                    style: miniModeStyleFromKey(s.miniModeStyle),
                    onChanged: (style) async {
                      HapticService.select();
                      await onSettingsChanged(
                        s.copyWith(miniModeStyle: style.name),
                      );
                    },
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إغلاق النافذة يخفيها في شريط النظام'),
                  subtitle: const Text(
                    'المؤقت يكمل في الخلفية. أوقف هذا الخيار ليغلق زر الإغلاق التطبيق بالكامل',
                  ),
                  value: s.closeToTray,
                  onChanged: (v) async {
                    HapticService.select();
                    await onSettingsChanged(s.copyWith(closeToTray: v));
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('التشغيل عند بدء تشغيل ويندوز'),
                  subtitle: const Text(
                    'يبدأ ساعتي صامتاً في شريط النظام بدون فتح نافذة',
                  ),
                  value: s.launchAtStartup,
                  onChanged: (v) async {
                    HapticService.select();
                    await onSettingsChanged(s.copyWith(launchAtStartup: v));
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('العدّ التنازلي في تلميح شريط النظام'),
                  subtitle: const Text(
                    'يظهر الوقت المتبقي عند المرور على أيقونة ساعتي. أوقفه لو مش عايز الوقت يبان',
                  ),
                  value: s.trayCountdown,
                  onChanged: (v) async {
                    HapticService.select();
                    await onSettingsChanged(s.copyWith(trayCountdown: v));
                  },
                ),
                if (onRecenterWindow != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.center_focus_strong_outlined),
                    title: const Text('موضع النافذة'),
                    subtitle: const Text('إعادة توسيط النافذة في الشاشة الحالية'),
                    trailing: const Icon(Icons.restart_alt_rounded),
                    onTap: () async {
                      HapticService.tap();
                      await onRecenterWindow!();
                    },
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        SettingsSectionCard(
          title: 'الصوت ومدة الجلسة',
          icon: Icons.graphic_eq_rounded,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('أصوات التطبيق'),
                  subtitle: const Text(
                    'نقرات البومودورو وأصوات الواجهة. منفصلة عن صوت التذكيرات',
                  ),
                  value: s.soundsEnabled,
                  onChanged: (v) async {
                    HapticService.select();
                    await onSettingsChanged(s.copyWith(soundsEnabled: v));
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.volume_up_outlined),
                  title: const Text('تجربة الصوت'),
                  subtitle: const Text('يشغّل نغمة واجهة قصيرة'),
                  onTap: () {
                    HapticService.tap();
                    SoundService.tap();
                  },
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'مدة الجلسة الافتراضية: ${s.focusMinutes} دقيقة',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final minutes in sessionPresets)
                            ChoiceChip(
                              key: ValueKey('desktop-session-$minutes'),
                              label: Text('$minutes د'),
                              selected: s.focusMinutes == minutes,
                              onSelected: (_) async {
                                HapticService.select();
                                await onSettingsChanged(
                                  s.copyWith(focusMinutes: minutes),
                                );
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'نفس مدة جلسة البومودورو اللي في قسم «المظهر والمتقدم» — الرقم واحد، والمكانين بيعدّلوه.',
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        const SettingsSectionCard(
          title: 'اختصارات لوحة المفاتيح',
          icon: Icons.keyboard_outlined,
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          children: [ShortcutReference()],
        ),
      ],
    );
  }
}

/// The read-only key reference.
///
/// It renders [saatyShortcuts] itself rather than a hand-written copy, so a
/// binding cannot ship without being documented (#32).
class ShortcutReference extends StatelessWidget {
  const ShortcutReference({super.key});

  /// One line per shortcut, with the five tab rows collapsed into `Ctrl + 1…5`.
  static List<({String keys, String what})> rows() {
    final result = <({String keys, String what})>[];
    final tabKeys = <String>[];
    void flushTabs() {
      if (tabKeys.isEmpty) return;
      result.add((keys: _range(tabKeys), what: 'التبديل بين التبويبات'));
      tabKeys.clear();
    }

    for (final shortcut in saatyShortcuts) {
      if (shortcut.id.startsWith('tab')) {
        tabKeys.add(shortcut.label);
        continue;
      }
      flushTabs();
      result.add((keys: shortcut.label, what: shortcut.description));
    }
    flushTabs();
    return result;
  }

  static String _range(List<String> labels) {
    if (labels.length < 2) return labels.first;
    final first = labels.first;
    final last = labels.last;
    final cut = first.lastIndexOf(' ') + 1;
    return '${first.substring(0, cut)}${first.substring(cut)}'
        '…${last.substring(last.lastIndexOf(' ') + 1)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows())
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Text(
                    row.keys,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    row.what,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        Text(
          'الاختصارات دي شغالة جوه نافذة ساعتي بس — مش اختصارات عامة على ويندوز.',
          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
        ),
      ],
    );
  }
}
