import 'package:flutter/material.dart';

import '../../platform/desktop_shell.dart';

/// The `miniModeStyle` picker for Desktop & Tray settings (#33).
///
/// Each card draws the shape it selects and states its window size, because the
/// difference between the three styles is the shape and the footprint, not the
/// name.
class MiniModeStyleCards extends StatelessWidget {
  const MiniModeStyleCards({
    super.key,
    required this.style,
    required this.onChanged,
  });

  final MiniModeStyle style;
  final ValueChanged<MiniModeStyle> onChanged;

  static const Map<MiniModeStyle, String> labels = {
    MiniModeStyle.card: 'كارت',
    MiniModeStyle.pill: 'شريط',
    MiniModeStyle.dock: 'دوك',
  };

  static const Map<MiniModeStyle, String> sizes = {
    MiniModeStyle.card: '320×228 • سجل 320×376',
    MiniModeStyle.pill: '392×72 • سجل 392×344',
    MiniModeStyle.dock: '264×368 • سجل 304×454',
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'شكل الوضع المصغّر',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 2),
        Text(
          'النافذة الصغيرة اللي تفضل فوق باقي البرامج',
          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final option in MiniModeStyle.values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: _StyleCard(
                    option: option,
                    selected: option == style,
                    onTap: () => onChanged(option),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final MiniModeStyle option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? cs.primary : cs.outlineVariant,
            width: selected ? 2 : 1,
          ),
          color: selected
              ? cs.primary.withValues(alpha: 0.08)
              : Colors.transparent,
        ),
        child: Column(
          children: [
            SizedBox(
              height: 46,
              child: Center(child: _Preview(option: option)),
            ),
            const SizedBox(height: 6),
            Text(
              MiniModeStyleCards.labels[option] ?? '',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? cs.primary : cs.onSurface,
              ),
            ),
            Text(
              MiniModeStyleCards.sizes[option] ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.option});

  final MiniModeStyle option;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fill = cs.surfaceContainerHighest;
    Widget box(double w, double h, {double radius = 5}) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: cs.outlineVariant),
      ),
    );
    return switch (option) {
      MiniModeStyle.card => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          box(62, 34),
          const SizedBox(height: 3),
          box(40, 4, radius: 2),
        ],
      ),
      MiniModeStyle.pill => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          box(84, 16),
          const SizedBox(height: 3),
          box(60, 8, radius: 2),
        ],
      ),
      MiniModeStyle.dock => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          box(34, 40),
          const SizedBox(width: 4),
          box(12, 40),
        ],
      ),
    };
  }
}
