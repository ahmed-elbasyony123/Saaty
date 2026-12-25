import 'package:flutter/material.dart';

import '../../models/app_tabs.dart';
import '../../services/update_check_service.dart';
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
    this.settingsSelected = false,
    this.syncLabel,
    this.sectionLabel = 'الأقسام',
    this.versionLabel = 'نسخة سطح المكتب',
    this.showVersionFooter = true,
    this.touchOptimized = false,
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

  /// Settings is not a tab, but the pane inside the shell is still a
  /// destination: the row shows itself as current while it is open (#32).
  final bool settingsSelected;

  /// One line of cloud-sync state for the footer, or null to hide it.
  final String? syncLabel;

  /// Small heading over the destinations.
  final String sectionLabel;

  /// Platform label in the version footer.
  final String versionLabel;

  /// Shows the desktop build line at the very bottom, as the mockups do.
  final bool showVersionFooter;

  /// Grows every row to a finger-sized target.
  ///
  /// The desktop rows are 40 px (destinations) and 38 px (utilities), which is
  /// right under a mouse and under the 48 dp guidance on a touch screen. The
  /// shell sets this on a device with no window manager, so a tablet gets 48 px
  /// rows and Windows keeps the heights it has today.
  final bool touchOptimized;

  bool get _iconOnly => metrics.sidebarIconOnly;

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);

    // A rounded panel inset from the window edge, not a strip welded to it.
    // The inset itself belongs to the shell, which applies the same one on all
    // four sides of the window and the same gap on the inner side, so this
    // widget is the panel and nothing else.
    return SizedBox(
      width: metrics.sidebarWidth,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.sidebar,
          borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
          border: Border.all(
            color: palette.border,
            width: SaatyShape.hairline,
          ),
        ),
        child: _panel(context, palette),
      ),
    );
  }

  Widget _panel(BuildContext context, SaatyPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_iconOnly)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              sectionLabel,
              style: SaatyType.labelStyle(palette.inkTertiary, size: 11),
            ),
          )
        else
          const SizedBox(height: 10),
        const SizedBox(height: 2),
        for (final tab in tabs)
          _SidebarDestination(
            tab: tab,
            selected: tab == activeTab,
            iconOnly: _iconOnly,
            palette: palette,
            touchOptimized: touchOptimized,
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
            shortcut: 'Ctrl + N',
            iconOnly: _iconOnly,
            palette: palette,
            touchOptimized: touchOptimized,
            onTap: onQuickCheckin!,
          ),
        if (onLock != null)
          _SidebarAction(
            icon: Icons.lock_outline,
            label: 'قفل الآن',
            shortcut: 'Ctrl + L',
            iconOnly: _iconOnly,
            palette: palette,
            touchOptimized: touchOptimized,
            onTap: onLock!,
          ),
        // Settings is a destination, not a utility: it is pinned above the
        // version line so it is always reachable from anywhere in the shell.
        if (onOpenSettings != null)
          Tooltip(
            message: 'الإعدادات — Ctrl + ,',
            child: _SidebarDestination(
              icon: Icons.settings_outlined,
              selectedIcon: Icons.settings,
              label: 'الإعدادات',
              selected: settingsSelected,
              iconOnly: _iconOnly,
              palette: palette,
              onTap: onOpenSettings!,
            ),
          ),
        if (syncLabel != null) _syncFooter(palette),
        if (showVersionFooter && !_iconOnly)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    versionLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
                  ),
                ),
                Text(
                  'v$kCurrentAppVersion',
                  style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
      ],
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
    this.tab,
    this.icon,
    this.selectedIcon,
    this.label,
    required this.selected,
    required this.iconOnly,
    required this.palette,
    required this.onTap,
    this.touchOptimized = false,
  }) : assert(tab != null || (icon != null && label != null));

  final SaatyTab? tab;

  /// Used for destinations that are not one of the five tabs, such as settings.
  final IconData? icon;
  final IconData? selectedIcon;
  final String? label;
  final bool selected;
  final bool iconOnly;
  final SaatyPalette palette;
  final VoidCallback onTap;
  final bool touchOptimized;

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
              height: widget.touchOptimized ? 48 : 40,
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
                    selected
                        ? (widget.selectedIcon ?? widget.tab!.selectedIcon)
                        : (widget.icon ?? widget.tab!.icon),
                    size: 18,
                    color: selected ? palette.accent : palette.inkSecondary,
                  ),
                  if (!widget.iconOnly) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.label ?? widget.tab!.label,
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
    this.shortcut,
    this.touchOptimized = false,
  });

  final IconData icon;
  final String label;

  /// The in-window shortcut that does the same thing, shown in the tooltip so
  /// the keys are discoverable where the button is (#32).
  final String? shortcut;
  final bool iconOnly;
  final SaatyPalette palette;
  final VoidCallback onTap;
  final bool touchOptimized;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Tooltip(
        message: shortcut == null ? label : '$label — $shortcut',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
            hoverColor: palette.hover,
            onTap: onTap,
            child: Container(
              height: touchOptimized ? 48 : 38,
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
