import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Atmospheric themes available in Horizon Focus View.
enum HorizonTheme {
  sageDawn('sage_dawn', 'فجر هادئ', Color(0xFF7B9A8C)),
  warmPaper('warm_paper', 'ورق دافئ', Color(0xFF0F766E)),
  goldenHour('golden_hour', 'شروق ذهبي', Color(0xFFD98A54)),
  twilight('twilight', 'غسق ليلي', Color(0xFF3B4F6B)),
  amoledNight('amoled_night', 'ليل AMOLED', Color(0xFF000000));

  const HorizonTheme(this.key, this.labelAr, this.swatchColor);

  final String key;
  final String labelAr;
  final Color swatchColor;

  static HorizonTheme fromKey(String? key) {
    for (final value in HorizonTheme.values) {
      if (value.key == key) return value;
    }
    return HorizonTheme.sageDawn;
  }

  HorizonPalette resolve({bool amoledDim = false}) {
    switch (this) {
      case HorizonTheme.sageDawn:
        return const HorizonPalette(
          skyTop: Color(0xFFC2D2C9),
          skyMid: Color(0xFFD9E3DC),
          skyHorizon: Color(0xFFECEBDA),
          skyHorizonWarm: Color(0xFFF3E7CB),
          celestialColor: Color(0xFFFFF8E6),
          celestialHalo: Color(0xFFFFF3D1),
          farRidge: Color(0xFF8AA497),
          midRidge: Color(0xFF5D7C6F),
          nearRidge: Color(0xFF2F4A42),
          mistColor: Color(0xFFE7ECE4),
          ink: Color(0xFF142420),
          inkMuted: Color(0xFF2F4841),
          accent: Color(0xFF0F766E),
          accentOn: Color(0xFFFFFFFF),
          chromeSurface: Color(0xFFEBF0EA),
          border: Color(0xFFAEC0B6),
          isDark: false,
          isAmoled: false,
          showStars: false,
          showBirds: true,
        );
      case HorizonTheme.warmPaper:
        return const HorizonPalette(
          skyTop: Color(0xFFE5DFD1),
          skyMid: Color(0xFFF1ECE1),
          skyHorizon: Color(0xFFF8F4EA),
          skyHorizonWarm: Color(0xFFF6E7CC),
          celestialColor: Color(0xFFFFF7E2),
          celestialHalo: Color(0xFFE8D5AC),
          farRidge: Color(0xFFB5B7A9),
          midRidge: Color(0xFF6B8A82),
          nearRidge: Color(0xFF214A47),
          mistColor: Color(0xFFF5F1E8),
          ink: Color(0xFF102027),
          inkMuted: Color(0xFF394B57),
          accent: Color(0xFF0F766E),
          accentOn: Color(0xFFFFFFFF),
          chromeSurface: Color(0xFFF6F2E9),
          border: Color(0xFFCFC8B8),
          isDark: false,
          isAmoled: false,
          showStars: false,
          showBirds: true,
        );
      case HorizonTheme.goldenHour:
        return const HorizonPalette(
          skyTop: Color(0xFFEBC6A6),
          skyMid: Color(0xFFF5DCC0),
          skyHorizon: Color(0xFFFBE9CF),
          skyHorizonWarm: Color(0xFFF2B581),
          celestialColor: Color(0xFFFFF6DE),
          celestialHalo: Color(0xFFFFCA8A),
          farRidge: Color(0xFFC98B68),
          midRidge: Color(0xFF8C5A4C),
          nearRidge: Color(0xFF422829),
          mistColor: Color(0xFFF8DFC4),
          ink: Color(0xFF2A1811),
          inkMuted: Color(0xFF5A372B),
          accent: Color(0xFF9A3412),
          accentOn: Color(0xFFFFFFFF),
          chromeSurface: Color(0xFFF8E6D2),
          border: Color(0xFFD6B294),
          isDark: false,
          isAmoled: false,
          showStars: false,
          showBirds: true,
        );
      case HorizonTheme.twilight:
        return const HorizonPalette(
          skyTop: Color(0xFF0D1829),
          skyMid: Color(0xFF182942),
          skyHorizon: Color(0xFF2A405C),
          skyHorizonWarm: Color(0xFF40536E),
          celestialColor: Color(0xFFF1F5F9),
          celestialHalo: Color(0xFF7FA6CF),
          farRidge: Color(0xFF20324A),
          midRidge: Color(0xFF162438),
          nearRidge: Color(0xFF0C1524),
          mistColor: Color(0xFF39506E),
          ink: Color(0xFFF1F5F9),
          inkMuted: Color(0xFFC4D1E0),
          accent: Color(0xFF7DD3FC),
          accentOn: Color(0xFF082032),
          chromeSurface: Color(0xFF152338),
          border: Color(0xFF334966),
          isDark: true,
          isAmoled: false,
          showStars: true,
          showBirds: false,
        );
      case HorizonTheme.amoledNight:
        return HorizonPalette(
          skyTop: const Color(0xFF000000),
          skyMid: const Color(0xFF000000),
          skyHorizon: const Color(0xFF000000),
          skyHorizonWarm: const Color(0xFF040908),
          celestialColor: amoledDim
              ? const Color(0xFF7A8582)
              : const Color(0xFFCBD5D2),
          celestialHalo: const Color(0xFF14B8A6),
          farRidge: amoledDim
              ? const Color(0xFF070C0B)
              : const Color(0xFF0E1715),
          midRidge: amoledDim
              ? const Color(0xFF050807)
              : const Color(0xFF0A1210),
          nearRidge: const Color(0xFF030505),
          mistColor: const Color(0xFF0C1715),
          ink: amoledDim
              ? Colors.white.withValues(alpha: 0.62)
              : const Color(0xFFE5E7EB),
          inkMuted: Colors.white.withValues(alpha: amoledDim ? 0.34 : 0.54),
          accent: const Color(0xFF14B8A6),
          accentOn: const Color(0xFF041F1C),
          chromeSurface: const Color(0xFF0D0D0D),
          border: const Color(0xFF232B29),
          isDark: true,
          isAmoled: true,
          showStars: !amoledDim,
          showBirds: false,
        );
    }
  }
}

/// Resolved colour tokens for a [HorizonTheme].
@immutable
class HorizonPalette {
  const HorizonPalette({
    required this.skyTop,
    required this.skyMid,
    required this.skyHorizon,
    required this.skyHorizonWarm,
    required this.celestialColor,
    required this.celestialHalo,
    required this.farRidge,
    required this.midRidge,
    required this.nearRidge,
    required this.mistColor,
    required this.ink,
    required this.inkMuted,
    required this.accent,
    required this.accentOn,
    required this.chromeSurface,
    required this.border,
    required this.isDark,
    required this.isAmoled,
    required this.showStars,
    required this.showBirds,
  });

  final Color skyTop;
  final Color skyMid;
  final Color skyHorizon;
  final Color skyHorizonWarm;
  final Color celestialColor;
  final Color celestialHalo;
  final Color farRidge;
  final Color midRidge;
  final Color nearRidge;
  final Color mistColor;
  final Color ink;
  final Color inkMuted;
  final Color accent;
  final Color accentOn;
  final Color chromeSurface;
  final Color border;
  final bool isDark;
  final bool isAmoled;
  final bool showStars;
  final bool showBirds;
}

/// Serene procedural mountain landscape that evolves gently with focus progress.
class SaatyHorizonBackdrop extends StatefulWidget {
  const SaatyHorizonBackdrop({
    super.key,
    required this.progress,
    required this.theme,
    this.amoledDim = false,
    this.animate = true,
  });

  /// Elapsed session progress (`0.0` start → `1.0` completion).
  final double progress;
  final HorizonTheme theme;
  final bool amoledDim;
  final bool animate;

  @override
  State<SaatyHorizonBackdrop> createState() => _SaatyHorizonBackdropState();
}

class _SaatyHorizonBackdropState extends State<SaatyHorizonBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ambientCtrl;

  bool get _shouldAnimate => widget.animate && !widget.amoledDim;

  @override
  void initState() {
    super.initState();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    if (_shouldAnimate) {
      _ambientCtrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant SaatyHorizonBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shouldRun = _shouldAnimate;
    if (shouldRun && !_ambientCtrl.isAnimating) {
      _ambientCtrl.repeat();
    } else if (!shouldRun && _ambientCtrl.isAnimating) {
      _ambientCtrl.stop();
    }
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.theme.resolve(amoledDim: widget.amoledDim);
    final clampedProgress = widget.progress.clamp(0.0, 1.0);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ambientCtrl,
        builder: (context, _) {
          return CustomPaint(
            painter: _HorizonLandscapePainter(
              palette: palette,
              progress: clampedProgress,
              ambientPhase: _ambientCtrl.value,
            ),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _HorizonLandscapePainter extends CustomPainter {
  const _HorizonLandscapePainter({
    required this.palette,
    required this.progress,
    required this.ambientPhase,
  });

  final HorizonPalette palette;
  final double progress;
  final double ambientPhase;

  static const List<Offset> _starSeeds = <Offset>[
    Offset(0.08, 0.11),
    Offset(0.17, 0.22),
    Offset(0.28, 0.08),
    Offset(0.39, 0.18),
    Offset(0.47, 0.09),
    Offset(0.58, 0.15),
    Offset(0.67, 0.07),
    Offset(0.76, 0.20),
    Offset(0.84, 0.12),
    Offset(0.92, 0.24),
    Offset(0.14, 0.34),
    Offset(0.33, 0.29),
    Offset(0.62, 0.31),
    Offset(0.81, 0.33),
    Offset(0.90, 0.09),
    Offset(0.24, 0.15),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final isPortrait = h > w * 1.15;

    final horizonBlended = Color.lerp(
      palette.skyHorizon,
      palette.skyHorizonWarm,
      progress,
    )!;

    // 1. Three-stop vertical sky gradient warming gently over the session.
    final skyRect = Offset.zero & size;
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.46, 1.0],
        colors: [palette.skyTop, palette.skyMid, horizonBlended],
      ).createShader(skyRect);
    canvas.drawRect(skyRect, skyPaint);

    // 2. Subtle twinkling stars for twilight and night palettes.
    if (palette.showStars) {
      final starPaint = Paint()..style = PaintingStyle.fill;
      for (var i = 0; i < _starSeeds.length; i++) {
        final seed = _starSeeds[i];
        final twinkle = 0.55 +
            0.45 * math.sin((ambientPhase * 2 * math.pi) + i * 1.37);
        final alpha = (palette.isAmoled ? 0.22 : 0.48) * twinkle;
        starPaint.color = Colors.white.withValues(alpha: alpha);
        final radius = i.isEven ? 1.5 : 1.0;
        canvas.drawCircle(
          Offset(seed.dx * w, seed.dy * h),
          radius,
          starPaint,
        );
      }
    }

    // 3. Rising sun or moon gliding along a calm arc off-center from the clock.
    final sunX = w * _lerp(isPortrait ? 0.22 : 0.20, isPortrait ? 0.36 : 0.36, progress);
    final sunY = h * _lerp(isPortrait ? 0.38 : 0.46, isPortrait ? 0.19 : 0.21, progress);
    final baseRadius = (math.min(w, h) * (isPortrait ? 0.068 : 0.056)).clamp(
      18.0,
      46.0,
    );
    final haloScale = palette.isAmoled ? 0.10 : 1.0;
    final haloRadii = [baseRadius * 3.4, baseRadius * 2.25, baseRadius * 1.5];
    final haloAlphas = [0.09, 0.15, 0.24];
    for (var i = 0; i < haloRadii.length; i++) {
      canvas.drawCircle(
        Offset(sunX, sunY),
        haloRadii[i],
        Paint()
          ..color = palette.celestialHalo.withValues(
            alpha: haloAlphas[i] * haloScale,
          ),
      );
    }
    canvas.drawCircle(
      Offset(sunX, sunY),
      baseRadius,
      Paint()
        ..color = palette.celestialColor.withValues(
          alpha: palette.isAmoled ? 0.28 : 0.94,
        ),
    );

    // 4. Soft drifting distant birds on dawn/daytime themes.
    if (palette.showBirds) {
      final birdPaint = Paint()
        ..color = palette.inkMuted.withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;

      final drift = (ambientPhase - 0.5) * 0.26;
      const flock = [
        (x: 0.68, y: 0.24, s: 7.0, flap: 0.0),
        (x: 0.72, y: 0.26, s: 5.5, flap: 1.4),
        (x: 0.75, y: 0.22, s: 4.8, flap: 2.8),
        (x: 0.64, y: 0.28, s: 4.4, flap: 4.1),
      ];
      for (final b in flock) {
        final bx = ((b.x + drift) % 1.18 - 0.09) * w;
        final by = (b.y + math.sin(ambientPhase * 2 * math.pi + b.flap) * 0.008) * h;
        final wingLift =
            b.s * (0.28 + 0.22 * math.sin(ambientPhase * 4 * math.pi + b.flap));
        final path = Path()
          ..moveTo(bx - b.s, by - wingLift * 0.4)
          ..quadraticBezierTo(bx - b.s * 0.4, by - wingLift, bx, by)
          ..quadraticBezierTo(bx + b.s * 0.4, by - wingLift, bx + b.s, by - wingLift * 0.4);
        canvas.drawPath(path, birdPaint);
      }
    }

    // 5. Three layered cubic-bezier mountain ranges with valley mist bands.
    final farBase = isPortrait ? 0.60 : 0.56;
    final midBase = isPortrait ? 0.71 : 0.68;
    final nearBase = isPortrait ? 0.82 : 0.80;

    _drawRidge(
      canvas,
      size,
      baseY: h * farBase,
      color: palette.farRidge,
      points: const [
        Offset(-0.04, 0.02),
        Offset(0.16, -0.07),
        Offset(0.34, 0.01),
        Offset(0.54, -0.09),
        Offset(0.76, -0.01),
        Offset(0.92, -0.08),
        Offset(1.06, 0.01),
      ],
    );

    _drawMistBand(
      canvas,
      size,
      topY: h * (farBase - 0.02),
      height: h * 0.14,
      opacity: palette.isAmoled ? 0.06 : (palette.isDark ? 0.18 : 0.42),
    );

    _drawRidge(
      canvas,
      size,
      baseY: h * midBase,
      color: palette.midRidge,
      points: const [
        Offset(-0.04, 0.00),
        Offset(0.12, -0.06),
        Offset(0.28, -0.02),
        Offset(0.47, -0.08),
        Offset(0.66, 0.00),
        Offset(0.84, -0.07),
        Offset(1.06, -0.01),
      ],
    );

    _drawMistBand(
      canvas,
      size,
      topY: h * (midBase - 0.01),
      height: h * 0.15,
      opacity: palette.isAmoled ? 0.05 : (palette.isDark ? 0.15 : 0.34),
    );

    _drawRidge(
      canvas,
      size,
      baseY: h * nearBase,
      color: palette.nearRidge,
      points: const [
        Offset(-0.04, -0.03),
        Offset(0.18, 0.02),
        Offset(0.38, -0.05),
        Offset(0.60, 0.01),
        Offset(0.82, -0.04),
        Offset(1.06, 0.02),
      ],
    );
  }

  void _drawRidge(
    Canvas canvas,
    Size size, {
    required double baseY,
    required Color color,
    required List<Offset> points,
  }) {
    final w = size.width;
    final h = size.height;
    final path = Path()..moveTo(points.first.dx * w, h);
    path.lineTo(points.first.dx * w, baseY + points.first.dy * h);

    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final x0 = p0.dx * w;
      final y0 = baseY + p0.dy * h;
      final x1 = p1.dx * w;
      final y1 = baseY + p1.dy * h;
      final cx = (x0 + x1) * 0.5;
      path.cubicTo(cx, y0, cx, y1, x1, y1);
    }

    path.lineTo(points.last.dx * w, h);
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _drawMistBand(
    Canvas canvas,
    Size size, {
    required double topY,
    required double height,
    required double opacity,
  }) {
    final rect = Rect.fromLTWH(0, topY, size.width, height);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          palette.mistColor.withValues(alpha: 0.0),
          palette.mistColor.withValues(alpha: opacity),
          palette.mistColor.withValues(alpha: 0.0),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  bool shouldRepaint(covariant _HorizonLandscapePainter oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.progress != progress ||
        oldDelegate.ambientPhase != ambientPhase;
  }
}
