import 'package:flutter/material.dart';

import '../../models/app_tabs.dart';
import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';

/// The shell's own navigation column.
///
/// In RTL it sits at the right of the window, next to the content, and it is
/// the only place navigation lives: five destinations on top, the utilities
/// pinned to the bottom. Below [SaatyMetrics.collapseBelow] the window gives it
/// 68 px and it drops to icons; above, 224 px with labels.
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({
    super.key,
    required this.tabs,
    required this.activeTab,
    required this.metrics,
    required this.onSelectTab,
    this.onQuickCheckin,
    this.onOpenSettings,
    this.onLock,
    this.streakDays,
    this.syncLabel,
  });

  /// Destinations in the order they should appear, already filtered by the
  /// user's settings.
  final List<SaatyTab> tabs;
  final SaatyTab activeTab;
  final SaatyMetrics metrics;
  final ValueChanged<int> onSelectTab;

  final VoidCallback? onQuickCheckin;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onLock;

  /// Shown in the brand header when there is a streak to show.
  final int? streakDays;

  /// One line of cloud-sync state for the footer, or null to hide it.
  final String? syncLabel;

  bool get _iconOnly => metrics.sidebarIconOnly;

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);

    return Container(
      width: metrics.sidebarWidth,
      color: palette.sidebar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _brandHeader(palette),
          const SizedBox(height: 8),
          for (final tab in tabs)
            _SidebarDestination(
              tab: tab,
              selected: tab == activeTab,
              iconOnly: _iconOnly,
              palette: palette,
              onTap: () => onSelectTab(tab.index),
            ),
          const Spacer(),
          Divider(
            height: 1,
            thickness: SaatyShape.hairline,
            color: palette.border,
          ),
          if (onQuickCheckin != null)
            _SidebarAction(
              icon: Icons.add_circle_outline,
              label: 'تسجيل سريع',
              iconOnly: _iconOnly,
              palette: palette,
              onTap: onQuickCheckin!,
            ),
          if (onLock != null)
            _SidebarAction(
              icon: Icons.lock_outline,
              label: 'قفل الآن',
              iconOnly: _iconOnly,
              palette: palette,
              onTap: onLock!,
            ),
          if (onOpenSettings != null)
            _SidebarAction(
              icon: Icons.settings_outlined,
              label: 'الإعدادات',
              iconOnly: _iconOnly,
              palette: palette,
              onTap: onOpenSettings!,
            ),
          if (syncLabel != null) _syncFooter(palette),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _brandHeader(SaatyPalette palette) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        _iconOnly ? 12 : 16,
        14,
        _iconOnly ? 12 : 16,
        6,
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: palette.accent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.hourglass_bottom,
              size: 17,
              color: Colors.white,
            ),
          ),
          if (!_iconOnly) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ساعتي',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SaatyType.headingStyle(palette.inkPrimary, size: 16),
                  ),
                  if (streakDays != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        '$streakDays يوم متتابع',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SaatyType.bodyStyle(
                          palette.inkTertiary,
                          size: 11,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _syncFooter(SaatyPalette palette) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        _iconOnly ? 0 : 16,
        8,
        _iconOnly ? 0 : 16,
        0,
      ),
      child: _iconOnly
          ? Center(
              child: Tooltip(
                message: syncLabel!,
                child: Icon(
                  Icons.cloud_outlined,
                  size: 16,
                  color: palette.inkTertiary,
                ),
              ),
            )
          : Text(
              syncLabel!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
            ),
    );
  }
}

class _SidebarDestination extends StatefulWidget {
  const _SidebarDestination({
    required this.tab,
    required this.selected,
    required this.iconOnly,
    required this.palette,
    required this.onTap,
  });

  final SaatyTab tab;
  final bool selected;
  final bool iconOnly;
  final SaatyPalette palette;
  final VoidCallback onTap;

  @override
  State<_SidebarDestination> createState() => _SidebarDestinationState();
}

class _SidebarDestinationState extends State<_SidebarDestination> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final selected = widget.selected;
    final background = selected
        ? palette.accent.withValues(alpha: 0.14)
        : _hovering
        ? palette.hover
        : Colors.transparent;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
            onTap: widget.onTap,
            child: Container(
              height: 40,
              padding: EdgeInsets.symmetric(
                horizontal: widget.iconOnly ? 0 : 12,
              ),
              alignment: widget.iconOnly
                  ? Alignment.center
                  : AlignmentDirectional.centerStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    selected ? widget.tab.selectedIcon : widget.tab.icon,
                    size: 18,
                    color: selected ? palette.accent : palette.inkSecondary,
                  ),
                  if (!widget.iconOnly) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.tab.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SaatyType.labelStyle(
                          selected ? palette.inkPrimary : palette.inkSecondary,
                          size: 13,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarAction extends StatelessWidget {
  const _SidebarAction({
    required this.icon,
    required this.label,
    required this.iconOnly,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool iconOnly;
  final SaatyPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
            hoverColor: palette.hover,
            onTap: onTap,
            child: Container(
              height: 38,
              padding: EdgeInsets.symmetric(horizontal: iconOnly ? 0 : 12),
              alignment: iconOnly
                  ? Alignment.center
                  : AlignmentDirectional.centerStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: palette.inkTertiary),
                  if (!iconOnly) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SaatyType.bodyStyle(
                          palette.inkTertiary,
                          size: 12,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
