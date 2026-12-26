import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/pomodoro_service.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';

/// Built-in colour palettes for the Flip Clock.
enum FlipClockTheme {
  app('app', 'ثيم التطبيق', Color(0xFF0F766E)),
  amoled('amoled', 'AMOLED', Color(0xFF000000)),
  classic('classic', 'فحمي كلاسيكي', Color(0xFF1F2227)),
  paper('paper', 'ورقي دافئ', Color(0xFFF4EFE6)),
  emerald('emerald', 'زمردي', Color(0xFF10B981)),
  cobalt('cobalt', 'أزرق ليلي', Color(0xFF38BDF8)),
  rose('rose', 'وردي داكن', Color(0xFFF472B6));

  const FlipClockTheme(this.key, this.labelAr, this.swatchColor);

  final String key;
  final String labelAr;
  final Color swatchColor;

  static FlipClockTheme fromKey(String? key) {
    for (final value in FlipClockTheme.values) {
      if (value.key == key) return value;
    }
    return FlipClockTheme.app;
  }

  FlipClockPalette resolve(
    SaatyPalette appPalette,
    Brightness appBrightness, {
    bool amoledDim = false,
  }) {
    if (amoledDim && this != FlipClockTheme.amoled) {
      return FlipClockTheme.amoled.resolve(
        appPalette,
        appBrightness,
        amoledDim: true,
      );
    }
    final isDarkApp = appBrightness == Brightness.dark;
    switch (this) {
      case FlipClockTheme.app:
        return FlipClockPalette(
          background: appPalette.canvas,
          topFace: isDarkApp
              ? Color.lerp(appPalette.card, appPalette.inkPrimary, 0.045)!
              : appPalette.card,
          bottomFace: isDarkApp
              ? appPalette.card
              : Color.lerp(appPalette.card, appPalette.sidebar, 0.45)!,
          border: appPalette.border,
          hingeGap: appPalette.canvas,
          hingePin: appPalette.border,
          ink: appPalette.inkPrimary,
          inkMuted: appPalette.inkSecondary,
          accent: appPalette.accent,
          accentOn: appPalette.accentOn,
          track: appPalette.track,
          chromeSurface: appPalette.sidebar,
          shadows: isDarkApp
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.34),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ]
              : [
                  BoxShadow(
                    color: const Color(0xFF0B1220).withValues(alpha: 0.09),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
          isPureBlack: false,
          isLight: !isDarkApp,
        );
      case FlipClockTheme.amoled:
        return FlipClockPalette(
          background: const Color(0xFF000000),
          topFace: const Color(0xFF141414),
          bottomFace: const Color(0xFF0B0B0B),
          border: const Color(0xFF232323),
          hingeGap: const Color(0xFF000000),
          hingePin: const Color(0xFF282828),
          ink: amoledDim
              ? Colors.white.withValues(alpha: 0.62)
              : const Color(0xFFE5E7EB),
          inkMuted: Colors.white.withValues(alpha: amoledDim ? 0.34 : 0.56),
          accent: appPalette.accent,
          accentOn: appPalette.accentOn,
          track: const Color(0xFF262626),
          chromeSurface: const Color(0xFF121212),
          shadows: const [],
          isPureBlack: true,
          isLight: false,
        );
      case FlipClockTheme.classic:
        return FlipClockPalette(
          background: const Color(0xFF111214),
          topFace: const Color(0xFF1F2227),
          bottomFace: const Color(0xFF181B20),
          border: const Color(0xFF2D323B),
          hingeGap: const Color(0xFF0B0C0E),
          hingePin: const Color(0xFF323842),
          ink: const Color(0xFFF8FAFC),
          inkMuted: const Color(0xFF9CA3AF),
          accent: const Color(0xFFF59E0B),
          accentOn: const Color(0xFF0B1220),
          track: const Color(0xFF374151),
          chromeSurface: const Color(0xFF1C1F24),
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.38),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
          isPureBlack: false,
          isLight: false,
        );
      case FlipClockTheme.paper:
        return FlipClockPalette(
          background: const Color(0xFFF4EFE6),
          topFace: const Color(0xFFFFFDF9),
          bottomFace: const Color(0xFFEDE7DB),
          border: const Color(0xFFD6CEC0),
          hingeGap: const Color(0xFFE6DFD2),
          hingePin: const Color(0xFFC7BDAE),
          ink: const Color(0xFF1C1917),
          inkMuted: const Color(0xFF57534E),
          accent: const Color(0xFFD97706),
          accentOn: const Color(0xFFFFFFFF),
          track: const Color(0xFFBEB5A5),
          chromeSurface: const Color(0xFFEAE3D6),
          shadows: [
            BoxShadow(
              color: const Color(0xFF1C1917).withValues(alpha: 0.10),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
          isPureBlack: false,
          isLight: true,
        );
      case FlipClockTheme.emerald:
        return FlipClockPalette(
          background: const Color(0xFF071614),
          topFace: const Color(0xFF0F2A25),
          bottomFace: const Color(0xFF0A1F1B),
          border: const Color(0xFF1B3D36),
          hingeGap: const Color(0xFF040E0D),
          hingePin: const Color(0xFF234D44),
          ink: const Color(0xFFECFDF5),
          inkMuted: const Color(0xFF86B8AB),
          accent: const Color(0xFF10B981),
          accentOn: const Color(0xFF042219),
          track: const Color(0xFF1F4D42),
          chromeSurface: const Color(0xFF0E2420),
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.40),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
          isPureBlack: false,
          isLight: false,
        );
      case FlipClockTheme.cobalt:
        return FlipClockPalette(
          background: const Color(0xFF080E1E),
          topFace: const Color(0xFF121F3B),
          bottomFace: const Color(0xFF0D172E),
          border: const Color(0xFF1E325C),
          hingeGap: const Color(0xFF050914),
          hingePin: const Color(0xFF263E70),
          ink: const Color(0xFFEFF6FF),
          inkMuted: const Color(0xFF93B4E0),
          accent: const Color(0xFF38BDF8),
          accentOn: const Color(0xFF081426),
          track: const Color(0xFF233A68),
          chromeSurface: const Color(0xFF101C36),
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.42),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
          isPureBlack: false,
          isLight: false,
        );
      case FlipClockTheme.rose:
        return FlipClockPalette(
          background: const Color(0xFF180B13),
          topFace: const Color(0xFF2B1523),
          bottomFace: const Color(0xFF210F1B),
          border: const Color(0xFF452338),
          hingeGap: const Color(0xFF10060C),
          hingePin: const Color(0xFF542B44),
          ink: const Color(0xFFFFF1F6),
          inkMuted: const Color(0xFFD8A0BE),
          accent: const Color(0xFFF472B6),
          accentOn: const Color(0xFF26091A),
          track: const Color(0xFF522842),
          chromeSurface: const Color(0xFF26121F),
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.40),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
          isPureBlack: false,
          isLight: false,
        );
    }
  }
}

/// Resolved colours for a [FlipClockTheme].
@immutable
class FlipClockPalette {
  final Color background;
  final Color topFace;
  final Color bottomFace;
  final Color border;
  final Color hingeGap;
  final Color hingePin;
  final Color ink;
  final Color inkMuted;
  final Color accent;
  final Color accentOn;
  final Color track;
  final Color chromeSurface;
  final List<BoxShadow> shadows;
  final bool isPureBlack;
  final bool isLight;

  const FlipClockPalette({
    required this.background,
    required this.topFace,
    required this.bottomFace,
    required this.border,
    required this.hingeGap,
    required this.hingePin,
    required this.ink,
    required this.inkMuted,
    required this.accent,
    required this.accentOn,
    required this.track,
    required this.chromeSurface,
    required this.shadows,
    required this.isPureBlack,
    required this.isLight,
  });
}

/// Mechanical split-flap clock inspired by classic desk flip clocks.
///
/// Renders two split-flap cards (minutes and seconds) either horizontally
/// (`MM : SS` for landscape phones, tablets, and desktops) or vertically
/// (`MM` over `SS` for portrait phones), with an optional corner badge (phase
/// label or overtime `+`) and an optional linear progress bar underneath.
class SaatyFlipClock extends StatelessWidget {
  final String minutesText;
  final String secondsText;
  final bool isOvertime;
  final String? phaseBadge;
  final double? progress;
  final bool showProgressBar;
  final bool amoledDim;
  final double maxTileHeight;
  final double maxTileWidth;
  final FlipClockTheme flipTheme;
  final Axis direction;

  const SaatyFlipClock({
    super.key,
    required this.minutesText,
    required this.secondsText,
    this.isOvertime = false,
    this.phaseBadge,
    this.progress,
    this.showProgressBar = true,
    this.amoledDim = false,
    this.maxTileHeight = 320,
    this.maxTileWidth = 300,
    this.flipTheme = FlipClockTheme.app,
    this.direction = Axis.horizontal,
  });

  factory SaatyFlipClock.fromSeconds({
    Key? key,
    required int remainingSec,
    String? phaseBadge,
    double? progress,
    bool showProgressBar = true,
    bool amoledDim = false,
    double maxTileHeight = 320,
    double maxTileWidth = 300,
    FlipClockTheme flipTheme = FlipClockTheme.app,
    Axis direction = Axis.horizontal,
  }) {
    final parsed = parseFormatted(PomodoroService.formatClock(remainingSec));
    return SaatyFlipClock(
      key: key,
      minutesText: parsed.minutes,
      secondsText: parsed.seconds,
      isOvertime: parsed.isOvertime,
      phaseBadge: phaseBadge,
      progress: progress,
      showProgressBar: showProgressBar,
      amoledDim: amoledDim,
      maxTileHeight: maxTileHeight,
      maxTileWidth: maxTileWidth,
      flipTheme: flipTheme,
      direction: direction,
    );
  }

  factory SaatyFlipClock.fromFormatted({
    Key? key,
    required String formatted,
    String? phaseBadge,
    double? progress,
    bool showProgressBar = true,
    bool amoledDim = false,
    double maxTileHeight = 320,
    double maxTileWidth = 300,
    FlipClockTheme flipTheme = FlipClockTheme.app,
    Axis direction = Axis.horizontal,
  }) {
    final parsed = parseFormatted(formatted);
    return SaatyFlipClock(
      key: key,
      minutesText: parsed.minutes,
      secondsText: parsed.seconds,
      isOvertime: parsed.isOvertime,
      phaseBadge: phaseBadge,
      progress: progress,
      showProgressBar: showProgressBar,
      amoledDim: amoledDim,
      maxTileHeight: maxTileHeight,
      maxTileWidth: maxTileWidth,
      flipTheme: flipTheme,
      direction: direction,
    );
  }

  /// Splits a formatted clock string such as `25:00`, `04:09`, `+04:31`, or
  /// `125:08` into its tile halves and overtime flag.
  static ({String minutes, String seconds, bool isOvertime}) parseFormatted(
    String formatted,
  ) {
    final trimmed = formatted.trim();
    final isOvertime = trimmed.startsWith('+');
    final body = isOvertime ? trimmed.substring(1) : trimmed;
    final parts = body.split(':');
    final minutes = parts.isNotEmpty && parts[0].isNotEmpty ? parts[0] : '00';
    final seconds = parts.length > 1 && parts[1].isNotEmpty ? parts[1] : '00';
    return (minutes: minutes, seconds: seconds, isOvertime: isOvertime);
  }

  @override
  Widget build(BuildContext context) {
    final appPalette = SaatyPaletteScope.paletteOf(context);
    final appBrightness = Theme.of(context).brightness;
    final style = flipTheme.resolve(
      appPalette,
      appBrightness,
      amoledDim: amoledDim,
    );
    final semanticLabel = '${isOvertime ? '+' : ''}$minutesText:$secondsText';
    final hasProgress = showProgressBar && progress != null;

    return Semantics(
      label: semanticLabel,
      container: true,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact =
                constraints.maxHeight.isFinite && constraints.maxHeight < 180;
            final barGap = compact ? 8.0 : 12.0;
            final barHeight = compact ? 4.0 : 5.0;
            final progressReserve = hasProgress
                ? (barGap + barHeight + 2.0)
                : 0.0;

            if (direction == Axis.vertical) {
              return _buildVertical(
                constraints: constraints,
                style: style,
                hasProgress: hasProgress,
                barGap: barGap,
                barHeight: barHeight,
                progressReserve: progressReserve,
              );
            }
            return _buildHorizontal(
              constraints: constraints,
              style: style,
              hasProgress: hasProgress,
              barGap: barGap,
              barHeight: barHeight,
              progressReserve: progressReserve,
            );
          },
        ),
      ),
    );
  }

  String? _badgeText(double tileWidth) {
    if (isOvertime) {
      return tileWidth < 110 ? '+' : '+ إضافي';
    }
    if (phaseBadge != null && phaseBadge!.isNotEmpty && tileWidth >= 100) {
      return phaseBadge!;
    }
    return null;
  }

  Color _badgeColor(FlipClockPalette style) {
    if (isOvertime) {
      return amoledDim
          ? style.accent.withValues(alpha: 0.65)
          : style.accent;
    }
    return amoledDim ? Colors.white.withValues(alpha: 0.32) : style.inkMuted;
  }

  Widget _progressBar(
    FlipClockPalette style,
    double width,
    double height,
    double gap,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: gap),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            width: width,
            height: height,
            child: LinearProgressIndicator(
              value: progress!.clamp(0.0, 1.0),
              backgroundColor: style.track.withValues(alpha: 0.45),
              valueColor: AlwaysStoppedAnimation<Color>(style.accent),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVertical({
    required BoxConstraints constraints,
    required FlipClockPalette style,
    required bool hasProgress,
    required double barGap,
    required double barHeight,
    required double progressReserve,
  }) {
    final maxW = constraints.maxWidth.isFinite
        ? constraints.maxWidth
        : maxTileWidth;
    final verticalGap = constraints.maxHeight.isFinite
        ? (constraints.maxHeight * 0.032).clamp(10.0, 18.0)
        : 14.0;
    const targetAspect = 1.12;
    final wLimit = maxW.clamp(80.0, maxTileWidth);

    double tileWidth;
    double tileHeight;
    if (constraints.maxHeight.isFinite) {
      final hLimit =
          ((constraints.maxHeight - progressReserve - verticalGap) / 2).clamp(
            64.0,
            maxTileHeight,
          );
      tileHeight = math.min(hLimit, wLimit / targetAspect);
      tileWidth = math.min(wLimit, tileHeight * targetAspect);
    } else {
      tileWidth = wLimit;
      tileHeight = math.min(maxTileHeight, tileWidth / targetAspect);
    }

    return SizedBox(
      width: tileWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _FlipFlapTile(
            key: const Key('flip_clock_minutes'),
            value: minutesText,
            width: tileWidth,
            height: tileHeight,
            style: style,
            cornerBadge: _badgeText(tileWidth),
            cornerBadgeColor: _badgeColor(style),
          ),
          SizedBox(height: verticalGap),
          _FlipFlapTile(
            key: const Key('flip_clock_seconds'),
            value: secondsText,
            width: tileWidth,
            height: tileHeight,
            style: style,
          ),
          if (hasProgress) _progressBar(style, tileWidth, barHeight, barGap),
        ],
      ),
    );
  }

  Widget _buildHorizontal({
    required BoxConstraints constraints,
    required FlipClockPalette style,
    required bool hasProgress,
    required double barGap,
    required double barHeight,
    required double progressReserve,
  }) {
    final maxW = constraints.maxWidth.isFinite
        ? constraints.maxWidth
        : (maxTileWidth * 2 + 24);
    final colonWidth = (maxW * 0.06).clamp(14.0, 32.0);
    final wLimit = ((maxW - colonWidth) / 2).clamp(64.0, maxTileWidth);
    const targetAspect = 0.88;

    double tileWidth;
    double tileHeight;
    if (constraints.maxHeight.isFinite) {
      final hLimit = (constraints.maxHeight - progressReserve).clamp(
        72.0,
        maxTileHeight,
      );
      tileHeight = math.min(hLimit, wLimit / targetAspect);
      tileWidth = math.min(wLimit, tileHeight * targetAspect);
    } else {
      tileWidth = wLimit;
      tileHeight = math.min(maxTileHeight, tileWidth / targetAspect);
    }

    final totalWidth = tileWidth * 2 + colonWidth;

    return SizedBox(
      width: totalWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _FlipFlapTile(
                key: const Key('flip_clock_minutes'),
                value: minutesText,
                width: tileWidth,
                height: tileHeight,
                style: style,
                cornerBadge: _badgeText(tileWidth),
                cornerBadgeColor: _badgeColor(style),
              ),
              _FlipColon(
                width: colonWidth,
                tileHeight: tileHeight,
                color: isOvertime
                    ? (amoledDim
                          ? style.accent.withValues(alpha: 0.55)
                          : style.accent)
                    : (amoledDim
                          ? Colors.white.withValues(alpha: 0.38)
                          : style.inkMuted),
              ),
              _FlipFlapTile(
                key: const Key('flip_clock_seconds'),
                value: secondsText,
                width: tileWidth,
                height: tileHeight,
                style: style,
              ),
            ],
          ),
          if (hasProgress) _progressBar(style, totalWidth, barHeight, barGap),
        ],
      ),
    );
  }
}

class _FlipColon extends StatelessWidget {
  final double width;
  final double tileHeight;
  final Color color;

  const _FlipColon({
    required this.width,
    required this.tileHeight,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final dotSize = (tileHeight * 0.075).clamp(5.0, 14.0);
    final gap = (tileHeight * 0.16).clamp(10.0, 32.0);
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: tileHeight,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [_dot(dotSize), SizedBox(height: gap), _dot(dotSize)],
        ),
      ),
    );
  }

  Widget _dot(double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _FlipFlapTile extends StatefulWidget {
  final String value;
  final double width;
  final double height;
  final FlipClockPalette style;
  final String? cornerBadge;
  final Color? cornerBadgeColor;

  const _FlipFlapTile({
    super.key,
    required this.value,
    required this.width,
    required this.height,
    required this.style,
    this.cornerBadge,
    this.cornerBadgeColor,
  });

  @override
  State<_FlipFlapTile> createState() => _FlipFlapTileState();
}

class _FlipFlapTileState extends State<_FlipFlapTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late String _previousValue;
  late String _currentValue;

  @override
  void initState() {
    super.initState();
    _previousValue = widget.value;
    _currentValue = widget.value;
    _controller = AnimationController(
      duration: const Duration(milliseconds: 420),
      vsync: this,
    )..value = 1.0;
  }

  @override
  void didUpdateWidget(covariant _FlipFlapTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _previousValue = oldWidget.value;
      _currentValue = widget.value;
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(
      (widget.width * 0.11).clamp(10.0, 24.0),
    );
    final pinW = (widget.width * 0.032).clamp(3.0, 6.0);
    final pinH = (widget.height * 0.11).clamp(10.0, 24.0);
    final badge = widget.cornerBadge;
    final badgeFontSize = (widget.width * 0.075).clamp(9.0, 14.0);

    return ExcludeSemantics(
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: widget.style.shadows,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              final animating = _controller.isAnimating;
              final bottomBaseValue = animating ? _previousValue : _currentValue;

              return Stack(
                fit: StackFit.expand,
                children: [
                  _half(value: _currentValue, isTop: true, radius: radius),
                  _half(value: bottomBaseValue, isTop: false, radius: radius),
                  if (animating && t < 0.5)
                    _buildTopFlap(
                      progress: Curves.easeInQuad.transform(t * 2),
                      radius: radius,
                    ),
                  if (animating && t >= 0.5)
                    _buildBottomFlap(
                      progress: Curves.easeOutCubic.transform((t - 0.5) * 2),
                      radius: radius,
                    ),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        border: Border.all(
                          color: widget.style.border,
                          width: 1.2,
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: Container(
                      height: 2.5,
                      width: double.infinity,
                      color: widget.style.hingeGap,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: pinW,
                      height: pinH,
                      decoration: BoxDecoration(
                        color: widget.style.hingePin,
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(3),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: pinW,
                      height: pinH,
                      decoration: BoxDecoration(
                        color: widget.style.hingePin,
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(3),
                        ),
                      ),
                    ),
                  ),
                  if (badge != null)
                    Positioned(
                      top: (widget.height * 0.055).clamp(5.0, 14.0),
                      left: (widget.width * 0.075).clamp(6.0, 18.0),
                      child: Directionality(
                        textDirection: TextDirection.rtl,
                        child: Text(
                          badge,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            fontFamily: SaatyType.family,
                            fontSize: badgeFontSize,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                            color: widget.cornerBadgeColor,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTopFlap({
    required double progress,
    required BorderRadius radius,
  }) {
    final angle = progress * math.pi / 2;
    return Align(
      alignment: Alignment.topCenter,
      child: Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0018)
          ..rotateX(angle),
        child: Stack(
          children: [
            _rawHalf(value: _previousValue, isTop: true, radius: radius),
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.28 * progress),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomFlap({
    required double progress,
    required BorderRadius radius,
  }) {
    final angle = -(1 - progress) * math.pi / 2;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Transform(
        alignment: Alignment.topCenter,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0018)
          ..rotateX(angle),
        child: Stack(
          children: [
            _rawHalf(value: _currentValue, isTop: false, radius: radius),
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.24 * (1 - progress)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _half({
    required String value,
    required bool isTop,
    required BorderRadius radius,
  }) {
    return Align(
      alignment: isTop ? Alignment.topCenter : Alignment.bottomCenter,
      child: _rawHalf(value: value, isTop: isTop, radius: radius),
    );
  }

  Widget _rawHalf({
    required String value,
    required bool isTop,
    required BorderRadius radius,
  }) {
    return ClipRect(
      child: Align(
        alignment: isTop ? Alignment.topCenter : Alignment.bottomCenter,
        heightFactor: 0.5,
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: isTop ? widget.style.topFace : widget.style.bottomFace,
            borderRadius: radius,
          ),
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: widget.width * 0.08),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontFamily: SaatyType.family,
                fontWeight: FontWeight.w900,
                fontSize: widget.height * 0.64,
                height: 1.0,
                fontFeatures: SaatyType.tabular,
                color: widget.style.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
