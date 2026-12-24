import 'package:flutter/material.dart';

/// Shared section header (icon + title) with the settings card wrapper below
/// it, so every settings section lines up without repeating the decoration.
class SettingsSectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final double spacing;

  /// When false the children already carry their own card styling and are
  /// rendered as-is under the shared header.
  final bool wrapCards;

  const SettingsSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.padding = EdgeInsets.zero,
    this.spacing = 14,
    this.wrapCards = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8, right: 4),
          child: Row(
            children: [
              Icon(icon, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: cs.primary,
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: spacing),
          if (wrapCards)
            Material(
              color: cs.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: cs.outlineVariant),
              ),
              child: Padding(padding: padding, child: children[i]),
            )
          else
            children[i],
        ],
      ],
    );
  }
}
