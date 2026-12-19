import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import 'saaty_lottie.dart';

/// 8.5-second Mythic Cutscene for unlocking the 300-hour "Big yahu" achievement.
///
/// Features the 2D Lineless Option D (Royal White & Blue) Saaty:
/// 1. Blackout + converging energy vortex + rotating seal + accelerating flickers (0.0–1.8s)
/// 2. Full-screen burst + volumetric god-rays + speed lines (1.8–3.8s)
/// 3. High-speed 1080° turbo spin with motion-trail ghosts + Slow-Mo hero flex (3.8–6.4s)
/// 4. Anticipation pullback → blazing stamp slam into top badge + heavy top-down screen shake (6.4–7.4s)
/// 5. Clean settle while the 22s theme audio keeps playing silently in the background
///    until the user takes any pointer action anywhere in the app.
class BigYahuCutsceneOverlay {
  BigYahuCutsceneOverlay._();

  static void _armStopAudioOnNextUserAction() {
    late final PointerRoute route;
    route = (PointerEvent event) {
      if (event is PointerDownEvent) {
        GestureBinding.instance.pointerRouter.removeGlobalRoute(route);
        SoundService.stopBigYahuThemeFadeOut();
      }
    };
    GestureBinding.instance.pointerRouter.addGlobalRoute(route);
  }

  static Future<void> show(
    BuildContext context, {
    Offset? badgeTargetGlobalCenter,
    bool isPreview = false,
  }) async {
    SoundService.playBigYahuTheme();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (ctx, _, __) => _BigYahuCutsceneDialog(
        badgeTarget: badgeTargetGlobalCenter,
        isPreview: isPreview,
      ),
    );
    // Keep the 22s audio playing naturally after the 8.5s animation ends
    // until the user takes any action anywhere in the app (no banner shown).
    if (SoundService.instance.isBigYahuPlaying) {
      _armStopAudioOnNextUserAction();
    }
  }
}

class _BigYahuCutsceneDialog extends StatefulWidget {
  final Offset? badgeTarget;
  final bool isPreview;

  const _BigYahuCutsceneDialog({
    this.badgeTarget,
    this.isPreview = false,
  });

  @override
  State<_BigYahuCutsceneDialog> createState() => _BigYahuCutsceneDialogState();
}

class _BigYahuCutsceneDialogState extends State<_BigYahuCutsceneDialog>
    with SingleTickerProviderStateMixin {
  static const double _totalSec = 8.5;

  late final AnimationController _ctrl;
  bool _heroBurstFired = false;
  bool _impactFired = false;

  final List<_Spark> _sparks = [];
  final List<_VortexDot> _vortex = [];

  @override
  void initState() {
    super.initState();
    final rng = math.Random(42);
    for (int i = 0; i < 46; i++) {
      _vortex.add(
        _VortexDot(
          angle: rng.nextDouble() * math.pi * 2,
          startDist: 140 + rng.nextDouble() * 240,
          speed: 2.4 + rng.nextDouble() * 3.2,
          size: 2.5 + rng.nextDouble() * 4.0,
          isWhite: i.isEven,
        ),
      );
    }

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 8500),
    )
      ..addListener(_onTick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          Navigator.of(context).pop();
        }
      })
      ..forward();
  }

  void _onTick() {
    final t = _ctrl.value * _totalSec;
    if (t >= 1.8 && !_heroBurstFired) {
      _heroBurstFired = true;
      HapticService.heavy();
    }
    if (t >= 7.05 && !_impactFired) {
      _impactFired = true;
      HapticService.celebrate();
      _seedImpactSparks();
    }
  }

  void _seedImpactSparks() {
    final rng = math.Random(99);
    const colors = [
      Colors.white,
      Color(0xFF60A5FA),
      Color(0xFF0038B8),
      Color(0xFFFFC800),
    ];
    _sparks.clear();
    for (int i = 0; i < 56; i++) {
      final a = (math.pi * 2 * i) / 56 + (rng.nextDouble() - 0.5) * 0.4;
      final spd = 110 + rng.nextDouble() * 260;
      _sparks.add(
        _Spark(
          angle: a,
          speed: spd,
          size: 3.5 + rng.nextDouble() * 5.0,
          color: colors[i % colors.length],
        ),
      );
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double _easeOutBack(double x) {
    final t = x.clamp(0.0, 1.0);
    const c1 = 1.70158;
    const c3 = c1 + 1;
    return 1 + c3 * math.pow(t - 1, 3) + c1 * math.pow(t - 1, 2);
  }

  double _easeInExpo(double x) {
    final t = x.clamp(0.0, 1.0);
    return t == 0 ? 0 : math.pow(2, 10 * t - 10).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final screenW = mq.size.width;
    final screenH = mq.size.height;
    final center = Offset(screenW / 2, screenH * 0.44);
    final target = widget.badgeTarget ?? Offset(screenW - 74, mq.padding.top + 132);
    final fullSize = math.min(screenW * 0.86, 330.0);

    return Material(
      color: Colors.transparent,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value * _totalSec;

          // Heavy top-down damped screen shake on stamp impact (7.05s -> 7.75s)
          Offset shakeOffset = Offset.zero;
          double shakeRot = 0.0;
          if (t >= 7.05 && t < 7.75) {
            final p = (t - 7.05) / 0.70;
            final decay = math.exp(-5.2 * p);
            final dy = math.sin(p * math.pi * 6.5) * 24.0 * decay;
            final dx = math.cos(p * math.pi * 8.0) * 9.0 * decay;
            shakeOffset = Offset(dx, dy.abs() * 0.45 + dy);
            shakeRot = math.sin(p * math.pi * 6.0) * 0.024 * decay;
          } else if (t > 1.25 && t < 1.8) {
            final p = (t - 1.25) / 0.55;
            shakeOffset = Offset(
              math.sin(t * 90) * 3.5 * p,
              math.cos(t * 75) * 3.5 * p,
            );
          }

          // Compute Option D Saaty actor position/scale/rotation across Acts 2..4
          bool showSaaty = t >= 1.8 && t < 7.06;
          Offset saatyPos = center;
          double saatySize = fullSize;
          double saatyRot = 0.0;
          double saatyScaleX = 1.0;
          double saatyScaleY = 1.0;
          double bellShake = 0.95;
          bool inSpin = t >= 3.8 && t < 5.3;

          if (t >= 1.8 && t < 2.35) {
            final p = (t - 1.8) / 0.55;
            final e = _easeOutBack(p);
            saatyScaleX = e;
            saatyScaleY = e;
            saatyRot = (1 - p) * -0.5;
          } else if (t >= 2.35 && t < 3.8) {
            final p = (t - 2.35) / 1.45;
            saatyScaleX = 1.0 + math.sin(p * math.pi * 4) * 0.045;
            saatyScaleY = 1.0 - math.sin(p * math.pi * 4) * 0.035;
            saatyRot = math.sin(t * 7) * 0.07;
          } else if (inSpin) {
            final p = (t - 3.8) / 1.5;
            final ease = p < 0.5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;
            saatyRot = ease * math.pi * 6; // 3 full spins (1080°)
            saatyScaleX = (0.88 + 0.16 * math.cos(saatyRot * 0.5).abs()) *
                (1 + math.sin(p * math.pi) * 0.1);
            saatyScaleY = 1 + math.sin(p * math.pi) * 0.08;
          } else if (t >= 5.3 && t < 6.4) {
            // Slow-Mo Hero Flex
            final p = (t - 5.3) / 1.1;
            saatyScaleX = 1.06 + math.sin(p * math.pi) * 0.04;
            saatyScaleY = 1.06 + math.sin(p * math.pi) * 0.04;
            saatyRot = math.sin(p * math.pi) * -0.04;
            bellShake = 0.35;
          } else if (t >= 6.4 && t < 6.75) {
            // Anticipation pullback
            final p = (t - 6.4) / 0.35;
            saatyPos = Offset(center.dx, center.dy + math.sin(p * math.pi * 0.5) * 26);
            saatyScaleX = 1.06 + p * 0.14;
            saatyScaleY = 1.06 - p * 0.14;
            saatyRot = -p * 0.18;
          } else if (t >= 6.75 && t < 7.06) {
            // Rocket slam into top badge slot
            final p = ((t - 6.75) / 0.30).clamp(0.0, 1.0);
            final e = _easeInExpo(p);
            final pullPos = Offset(center.dx, center.dy + 26);
            saatyPos = Offset.lerp(pullPos, target, e)!;
            saatySize = fullSize + (78.0 - fullSize) * e;
            saatyRot = -0.18 + e * math.pi * 2.0;
          }

          return Transform.translate(
            offset: shakeOffset,
            child: Transform.rotate(
              angle: shakeRot,
              child: Stack(
                children: [
                  // Background VFX Canvas (Blackout, Vortex, God Rays, Speed Lines, Flickers, Shockwaves, Sparks)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BigYahuVfxPainter(
                        t: t,
                        center: center,
                        target: target,
                        vortex: _vortex,
                        sparks: _sparks,
                      ),
                    ),
                  ),

                  // Spinning Motion-Blur Ghost Trails during Act 3 turbo spin
                  if (inSpin)
                    for (int g = 2; g >= 1; g--)
                      Positioned(
                        left: saatyPos.dx - saatySize / 2,
                        top: saatyPos.dy - saatySize / 2,
                        width: saatySize,
                        height: saatySize,
                        child: Opacity(
                          opacity: 0.16 / g,
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..rotateZ(saatyRot - g * 0.25)
                              ..scale(saatyScaleX, saatyScaleY),
                            child: SaatyLottie(
                              assetName: 'mascot_big_yahu.json',
                              size: saatySize,
                              moodOverride: SaatyMood.bigYahu,
                              rigOverride: SaatyRigPose(
                                mood: SaatyMood.bigYahu,
                                bellShake: 1.0,
                                handSpeed: 10.0,
                              ),
                            ),
                          ),
                        ),
                      ),

                  // Main Full-Screen 2D Option D Saaty
                  if (showSaaty)
                    Positioned(
                      left: saatyPos.dx - saatySize / 2,
                      top: saatyPos.dy - saatySize / 2,
                      width: saatySize,
                      height: saatySize,
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..rotateZ(saatyRot)
                          ..scale(saatyScaleX, saatyScaleY),
                        child: SaatyLottie(
                          assetName: 'mascot_big_yahu.json',
                          size: saatySize,
                          moodOverride: SaatyMood.bigYahu,
                          rigOverride: SaatyRigPose(
                            mood: SaatyMood.bigYahu,
                            bellShake: bellShake,
                            handSpeed: inSpin ? 12.0 : 2.5,
                          ),
                        ),
                      ),
                    ),

                  // Kinetic Mythic Title Banner during Acts 2..3
                  if (t >= 2.0 && t < 6.45)
                    Positioned(
                      left: 20,
                      right: 20,
                      top: center.dy + fullSize * 0.52,
                      child: Opacity(
                        opacity: ((t - 2.0) / 0.35).clamp(0.0, 1.0) *
                            (t > 6.1 ? ((6.45 - t) / 0.35).clamp(0.0, 1.0) : 1.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0038B8).withOpacity(0.75),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.45),
                                ),
                              ),
                              child: const Text(
                                'MYTHIC ACHIEVEMENT • 300 HOURS',
                                style: TextStyle(
                                  color: Color(0xFFDBEAFE),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'BIG YAHU',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 38,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.2,
                                shadows: [
                                  Shadow(
                                    color: Color(0xFF0038B8),
                                    blurRadius: 24,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              '+5,000 XP',
                              style: TextStyle(
                                color: Color(0xFFFFC800),
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Subtle Skip Button (top-left) for replays/previews
                  if (t > 0.6 && t < 7.2)
                    Positioned(
                      top: mq.padding.top + 12,
                      left: 16,
                      child: GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.45),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.25),
                            ),
                          ),
                          child: const Text(
                            'تخطي ⏭',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _VortexDot {
  final double angle;
  final double startDist;
  final double speed;
  final double size;
  final bool isWhite;

  _VortexDot({
    required this.angle,
    required this.startDist,
    required this.speed,
    required this.size,
    required this.isWhite,
  });
}

class _Spark {
  final double angle;
  final double speed;
  final double size;
  final Color color;

  _Spark({
    required this.angle,
    required this.speed,
    required this.size,
    required this.color,
  });
}

class _BigYahuVfxPainter extends CustomPainter {
  final double t;
  final Offset center;
  final Offset target;
  final List<_VortexDot> vortex;
  final List<_Spark> sparks;

  _BigYahuVfxPainter({
    required this.t,
    required this.center,
    required this.target,
    required this.vortex,
    required this.sparks,
  });

  void _drawStarSeal(Canvas canvas, Offset c, double rad, Color color, double lw) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = lw
      ..strokeJoin = StrokeJoin.round;
    for (final dir in [1.0, -1.0]) {
      final path = Path();
      for (int i = 0; i < 3; i++) {
        final a = (i * 2 * math.pi) / 3 - (dir == 1.0 ? math.pi / 2 : -math.pi / 2);
        final pt = Offset(c.dx + math.cos(a) * rad, c.dy + math.sin(a) * rad);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, p);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Offset.zero & size;

    // ACT 1: Blackout + Converging Energy Vortex + Rotating Seal + Accelerating Flickers (0.0 -> 1.8s)
    if (t < 1.8) {
      final p = (t / 1.8).clamp(0.0, 1.0);
      canvas.drawRect(
        fullRect,
        Paint()..color = const Color(0xFF030816).withOpacity((p * 1.4).clamp(0.0, 0.92)),
      );

      for (final d in vortex) {
        final ang = d.angle + t * (2.5 + p * 6.5);
        final dist = math.max(8.0, d.startDist * (1.0 - p * 0.92));
        final pos = Offset(center.dx + math.cos(ang) * dist, center.dy + math.sin(ang) * dist);
        canvas.drawCircle(
          pos,
          d.size * (0.6 + p * 0.5),
          Paint()
            ..color = (d.isWhite ? Colors.white : const Color(0xFF60A5FA))
                .withOpacity(0.35 + p * 0.65),
        );
      }

      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(t * (1.2 + p * 4.8));
      final sealR = 135 * (1 - p * 0.42) + math.sin(t * 24) * 4;
      _drawStarSeal(
        canvas,
        Offset.zero,
        sealR,
        const Color(0xFF60A5FA).withOpacity(0.25 + p * 0.75),
        3 + p * 3,
      );
      canvas.restore();

      final freq = 5 + p * 18;
      final flick = math.pow(math.max(0.0, math.sin(t * freq * math.pi)), 8).toDouble();
      if (flick > 0.15) {
        canvas.drawRect(
          fullRect,
          Paint()
            ..color = (flick > 0.6 ? Colors.white : const Color(0xFF2563EB))
                .withOpacity(flick * 0.40),
        );
      }
      return;
    }

    // ACT 2 & 3: Royal Blue Radial Glow + God Rays + Speed Lines + Strobe Flickers (1.8 -> 6.4s)
    if (t < 6.4) {
      final bgPaint = Paint()
        ..shader = RadialGradient(
          center: Alignment(
            (center.dx / size.width) * 2 - 1,
            (center.dy / size.height) * 2 - 1,
          ),
          radius: 0.95,
          colors: const [
            Color(0xCC0038B8),
            Color(0xF007112E),
            Color(0xF8030712),
          ],
        ).createShader(fullRect);
      canvas.drawRect(fullRect, bgPaint);

      // Rotating volumetric god-rays
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(t * 0.85);
      for (int i = 0; i < 14; i++) {
        canvas.rotate((math.pi * 2) / 14);
        final ray = Path()
          ..moveTo(0, 0)
          ..lineTo(-24, -size.height)
          ..lineTo(24, -size.height)
          ..close();
        canvas.drawPath(
          ray,
          Paint()
            ..color = i.isEven
                ? Colors.white.withOpacity(0.11)
                : const Color(0xFF3B82F6).withOpacity(0.12),
        );
      }
      canvas.restore();

      // Speed lines
      final inSpin = t >= 3.8 && t < 5.3;
      final lineCount = inSpin ? 30 : 14;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      for (int i = 0; i < lineCount; i++) {
        final a = (i / lineCount) * math.pi * 2 + t * (inSpin ? 2.4 : 0.4);
        final innerR = inSpin ? 130 + ((i * 37 + t * 240) % 70) : 165.0;
        final outerR = size.height;
        canvas.drawLine(
          Offset(math.cos(a) * innerR, math.sin(a) * innerR),
          Offset(math.cos(a) * outerR, math.sin(a) * outerR),
          Paint()
            ..color = i % 3 == 0
                ? Colors.white.withOpacity(0.26)
                : const Color(0xFF60A5FA).withOpacity(0.22)
            ..strokeWidth = inSpin ? 2.4 : 1.4,
        );
      }
      canvas.restore();

      // Initial burst shockwave (1.8 -> 2.45s)
      if (t < 2.45) {
        final p = (t - 1.8) / 0.65;
        canvas.drawCircle(
          center,
          24 + p * 320,
          Paint()
            ..color = Colors.white.withOpacity((1 - p).clamp(0.0, 1.0))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8 * (1 - p),
        );
      }

      // Beat Flickers
      final beatFlash = t < 2.05
          ? (1 - (t - 1.8) / 0.25) * 0.80
          : (inSpin ? math.pow(math.max(0.0, math.sin(t * 20)), 10).toDouble() * 0.40 : 0.0);
      if (beatFlash > 0.05) {
        canvas.drawRect(fullRect, Paint()..color = Colors.white.withOpacity(beatFlash));
      }
      return;
    }

    // ACT 4 & 5: Backdrop Fade + Target Reticle + Impact Flash + Shockwaves + Radial Sparks (6.4 -> 8.5s)
    if (t < 7.05) {
      final p = ((t - 6.4) / 0.65).clamp(0.0, 1.0);
      canvas.drawRect(
        fullRect,
        Paint()..color = const Color(0xFF040A1A).withOpacity(0.82 * (1 - p)),
      );
      // Glowing target reticle on badge slot
      canvas.drawCircle(
        target,
        46 + math.sin(t * 32) * 5,
        Paint()
          ..color = const Color(0xFF60A5FA).withOpacity(0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    } else {
      final dtImp = t - 7.05;
      // Impact Flash
      if (dtImp < 0.34) {
        final decay = (1 - dtImp / 0.34).clamp(0.0, 1.0);
        canvas.drawRect(
          fullRect,
          Paint()..color = const Color(0xFFDBEAFE).withOpacity(decay * 0.72),
        );
      }
      // Double expanding shockwave from badge slot
      if (dtImp < 0.85) {
        final p = (dtImp / 0.85).clamp(0.0, 1.0);
        final ease = 1 - math.pow(1 - p, 3);
        canvas.drawCircle(
          target,
          20 + ease * 260,
          Paint()
            ..color = Colors.white.withOpacity((1 - p).clamp(0.0, 1.0))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7 * (1 - p),
        );
        canvas.drawCircle(
          target,
          14 + ease * 190,
          Paint()
            ..color = const Color(0xFF60A5FA).withOpacity((1 - p).clamp(0.0, 1.0))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5 * (1 - p),
        );
      }
      // Radial sparks explosion
      if (dtImp < 1.35) {
        final alpha = (1 - dtImp / 1.35).clamp(0.0, 1.0);
        for (final sp in sparks) {
          final px = target.dx + math.cos(sp.angle) * sp.speed * dtImp;
          final py = target.dy + math.sin(sp.angle) * sp.speed * dtImp + 120 * dtImp * dtImp;
          canvas.drawCircle(
            Offset(px, py),
            sp.size * alpha,
            Paint()..color = sp.color.withOpacity(alpha),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BigYahuVfxPainter oldDelegate) => oldDelegate.t != t;
}
