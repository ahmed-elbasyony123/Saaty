import 'package:flutter/material.dart';

import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';

/// The frameless window's own title bar.
///
/// The OS chrome is hidden (`TitleBarStyle.hidden`), so this strip carries the
/// three things the user needs from it and nothing else: where they are, their
/// streak, and the caption controls. Dragging and the double-click-to-maximize
/// are reported to the caller, which owns the window manager.
class DesktopTitleBar extends StatefulWidget {
  const DesktopTitleBar({
    super.key,
    required this.title,
    this.streakDays,
    this.onMinimize,
    this.onMaximizeToggle,
    this.onClose,
    this.onDragStart,
    this.isMaximized = false,
  });

  /// Title of the active screen.
  final String title;

  /// Consecutive-day streak shown in the pill. Hidden when null.
  final int? streakDays;

  final VoidCallback? onMinimize;
  final VoidCallback? onMaximizeToggle;
  final VoidCallback? onClose;

  /// Called when the user starts dragging the bar; the shell moves the window.
  final VoidCallback? onDragStart;

  final bool isMaximized;

  static const String minimizeTooltip = 'تصغير';
  static const String maximizeTooltip = 'تكبير';
  static const String restoreTooltip = 'استعادة';
  static const String closeTooltip = 'إغلاق';

  @override
  State<DesktopTitleBar> createState() => _DesktopTitleBarState();
}

class _DesktopTitleBarState extends State<DesktopTitleBar> {
  bool _hoveringClose = false;

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);

    return Container(
      height: SaatyShape.titleBarHeight,
      decoration: BoxDecoration(
        color: palette.sidebar,
        border: Border(
          bottom: BorderSide(color: palette.border, width: SaatyShape.hairline),
        ),
      ),
      child: Row(
        // The strip itself is laid out LTR so the caption controls always land
        // on the far right, as every Windows window puts them, even though the
        // app's content is RTL.
        textDirection: TextDirection.ltr,
        children: [
          const SizedBox(width: 12),
          if (widget.streakDays != null) ...[
            _StreakPill(days: widget.streakDays!, palette: palette),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => widget.onDragStart?.call(),
              onDoubleTap: widget.onMaximizeToggle,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SaatyType.labelStyle(palette.inkSecondary, size: 13),
                  ),
                ),
              ),
            ),
          ),
          // The caption controls stay LTR even though the app is RTL: a Windows
          // window puts them on the right in the same order every time.
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _CaptionButton(
                  icon: Icons.remove,
                  tooltip: DesktopTitleBar.minimizeTooltip,
                  palette: palette,
                  onPressed: widget.onMinimize,
                ),
                _CaptionButton(
                  icon: widget.isMaximized
                      ? Icons.filter_none
                      : Icons.crop_square,
                  tooltip: widget.isMaximized
                      ? DesktopTitleBar.restoreTooltip
                      : DesktopTitleBar.maximizeTooltip,
                  palette: palette,
                  onPressed: widget.onMaximizeToggle,
                ),
                MouseRegion(
                  onEnter: (_) => setState(() => _hoveringClose = true),
                  onExit: (_) => setState(() => _hoveringClose = false),
                  child: _CaptionButton(
                    icon: Icons.close,
                    tooltip: DesktopTitleBar.closeTooltip,
                    palette: palette,
                    hoverColor: const Color(0xFFE81123),
                    hovering: _hoveringClose,
                    onPressed: widget.onClose,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StreakPill extends StatelessWidget {
  const _StreakPill({required this.days, required this.palette});

  final int days;
  final SaatyPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
        border: Border.all(color: palette.border, width: SaatyShape.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.local_fire_department, size: 13, color: palette.accent),
          const SizedBox(width: 4),
          Text(
            '$days',
            style: SaatyType.labelStyle(palette.inkPrimary, size: 12),
          ),
        ],
      ),
    );
  }
}

class _CaptionButton extends StatelessWidget {
  const _CaptionButton({
    required this.icon,
    required this.tooltip,
    required this.palette,
    this.onPressed,
    this.hoverColor,
    this.hovering = false,
  });

  final IconData icon;
  final String tooltip;
  final SaatyPalette palette;
  final VoidCallback? onPressed;
  final Color? hoverColor;
  final bool hovering;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: SaatyShape.captionButtonSize.width,
        height: SaatyShape.titleBarHeight,
        child: Material(
          color: hovering && hoverColor != null
              ? hoverColor!
              : Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            hoverColor: hoverColor ?? palette.hover,
            child: Icon(
              icon,
              size: 14,
              color: hovering && hoverColor != null
                  ? Colors.white
                  : palette.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
