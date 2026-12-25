import 'package:flutter/material.dart';

import '../../theme/desktop_theme.dart';
import '../../theme/desktop_tokens.dart';

/// The frameless window's own title bar, arranged the way the approved
/// mockups fix it: app name and streak at the far right, the active screen's
/// title centred on the window, and the caption controls at the far left in
/// Windows order. Dragging and the double-click-to-maximize are reported to the
/// caller, which owns the window manager.
class DesktopTitleBar extends StatefulWidget {
  const DesktopTitleBar({
    super.key,
    required this.title,
    this.appName = 'ساعتي',
    this.streakDays,
    this.onMinimize,
    this.onMaximizeToggle,
    this.onClose,
    this.onDragStart,
    this.isMaximized = false,
    this.showWindowControls = true,
  });

  /// Title of the active screen, centred in the bar.
  final String title;

  /// The app's own name, at the far right of the bar.
  final String appName;

  /// Consecutive-day streak shown next to the app name. Hidden when null.
  final int? streakDays;

  final VoidCallback? onMinimize;
  final VoidCallback? onMaximizeToggle;
  final VoidCallback? onClose;

  /// Called when the user starts dragging the bar; the shell moves the window.
  final VoidCallback? onDragStart;

  final bool isMaximized;

  /// Whether this device has a window manager behind the bar.
  ///
  /// A phone or tablet in the wide shell gets the bar's title, brand and
  /// streak, but there is nothing for minimise, maximise, close or a drag to
  /// act on, so those are not drawn at all. It is decided by capability, not
  /// by width: a narrow Windows window keeps its caption and a wide tablet
  /// never gets one.
  final bool showWindowControls;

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
        color: palette.canvas,
        border: Border(
          bottom: BorderSide(color: palette.border, width: SaatyShape.hairline),
        ),
      ),
      child: Stack(
        children: [
          // The screen title sits on the window's centre line, not on the
          // centre of whatever space the controls and brand leave over.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: widget.onDragStart == null
                  ? null
                  : (_) => widget.onDragStart!.call(),
              onDoubleTap: widget.onMaximizeToggle,
              child: Center(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SaatyType.labelStyle(palette.inkSecondary, size: 13),
                ),
              ),
            ),
          ),
          Row(
            // The strip is laid out LTR so the caption controls always land on
            // the far left and the brand on the far right, as Windows does,
            // whatever direction the app's own content runs in.
            textDirection: TextDirection.ltr,
            children: [
              // Caption controls: far left, in the same order every Windows
              // window uses, whatever the app's own direction is.
              if (widget.showWindowControls)
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Mirrored for an RTL Windows: close on the outer (left)
                    // edge, then maximize, then minimize.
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
                    _CaptionButton(
                      icon: Icons.remove,
                      tooltip: DesktopTitleBar.minimizeTooltip,
                      palette: palette,
                      onPressed: widget.onMinimize,
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // Brand and streak at the far right.
              Directionality(
                textDirection: TextDirection.rtl,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.appName,
                        style: SaatyType.headingStyle(
                          palette.inkPrimary,
                          size: 13,
                        ),
                      ),
                      if (widget.streakDays != null) ...[
                        const SizedBox(width: 10),
                        _StreakPill(days: widget.streakDays!, palette: palette),
                      ],
                    ],
                  ),
                ),
              ),
            ],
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.local_fire_department, size: 13, color: palette.accent),
        const SizedBox(width: 4),
        Text(
          '$days يوم',
          style: SaatyType.labelStyle(palette.inkSecondary, size: 12),
        ),
      ],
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
