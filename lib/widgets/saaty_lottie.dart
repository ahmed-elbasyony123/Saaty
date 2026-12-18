import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';

/// Expressive moods supported by the V2 Lineless Duolingo Rigged Vector Saaty.
enum SaatyMood {
  confident,
  focused,
  panicked,
  bored,
  celebrating,
  relaxed,
}

/// Optional frame-by-frame bone/rig override driven by [SaatyCutsceneOverlay]
/// (or live playgrounds) at 60fps.
class SaatyRigPose {
  final SaatyMood mood;
  final double bellShake; // 0..1 intensity of twin bell shaking + ring arcs
  final double handSpeed; // 1.0 normal, -14.0 rapid rewind, 4.0 fast forward
  final double visorDrop; // 0..1 sliding cyan focus visor
  final double crownDrop; // 0..1 dropping golden crown
  final double sweatDrop; // 0..1 animated panic sweat drop
  final double jumpY; // negative = up, relative to size
  final double squash; // 0 = neutral, >0 squash wide, <0 stretch tall
  final double tilt; // radians
  final double pupilX; // -1..1
  final double pupilY; // -1..1
  final double blink; // 0 = open, 1 = closed

  const SaatyRigPose({
    this.mood = SaatyMood.confident,
    this.bellShake = 0.0,
    this.handSpeed = 1.0,
    this.visorDrop = 0.0,
    this.crownDrop = 0.0,
    this.sweatDrop = 0.0,
    this.jumpY = 0.0,
    this.squash = 0.0,
    this.tilt = 0.0,
    this.pupilX = 0.0,
    this.pupilY = 0.0,
    this.blink = 0.0,
  });
}

/// V2 Authentic Lineless Duolingo-style Rigged Vector Mascot ("ساعو" — Saaty).
///
/// Keeps the legacy [SaatyLottie] class name and constructor parameters so
/// every screen in the app automatically upgrades to the rigged vector puppet
/// with zero black outlines, zero blush cheeks, and crisp geometric shading.
class SaatyLottie extends StatefulWidget {
  final String assetName;
  final double size;
  final bool repeat;
  final bool animate;
  final String accessoryKey; // '' | 'crown' | 'visor' | 'halo'
  final IconData fallbackIcon;
  final Color fallbackColor;
  final SaatyMood? moodOverride;
  final SaatyRigPose? rigOverride;
  final bool interactive;

  const SaatyLottie({
    super.key,
    required this.assetName,
    this.size = 110,
    this.repeat = true,
    this.animate = true,
    this.accessoryKey = '',
    // Keep backwards compatibility parameter name
    String accessoryEmoji = '',
    this.fallbackIcon = Icons.auto_awesome_rounded,
    this.fallbackColor = const Color(0xFF0F766E),
    this.moodOverride,
    this.rigOverride,
    this.interactive = false,
  }) : _legacyAccessory = accessoryEmoji;

  final String _legacyAccessory;

  @override
  State<SaatyLottie> createState() => _SaatyLottieState();
}

class _SaatyLottieState extends State<SaatyLottie>
    with TickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final AnimationController _tapCtrl;
  double _elapsedSec = 0;
  DateTime _lastTick = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    _tapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
    if (widget.animate) {
      if (widget.repeat) {
        _ctrl.repeat();
      } else {
        _ctrl.forward();
      }
    }
    _ctrl.addListener(_onTick);
  }

  void _onTick() {
    final now = DateTime.now();
    final dt = now.difference(_lastTick).inMicroseconds / 1000000.0;
    _lastTick = now;
    if (dt > 0 && dt < 0.25) {
      _elapsedSec += dt;
    }
  }

  @override
  void didUpdateWidget(covariant SaatyLottie oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate ||
        widget.repeat != oldWidget.repeat) {
      if (widget.animate) {
        _lastTick = DateTime.now();
        if (widget.repeat) {
          _ctrl.repeat();
        } else {
          _ctrl.forward(from: 0);
        }
      } else {
        _ctrl.stop();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onTick);
    _ctrl.dispose();
    _tapCtrl.dispose();
    super.dispose();
  }

  SaatyMood _resolveMood() {
    if (widget.moodOverride != null) return widget.moodOverride!;
    final name = widget.assetName.toLowerCase();
    if (name.contains('focus') || name.contains('zen')) {
      return SaatyMood.focused;
    }
    if (name.contains('nudge') ||
        name.contains('worried') ||
        name.contains('panic')) {
      return SaatyMood.panicked;
    }
    if (name.contains('empty') ||
        name.contains('sad') ||
        name.contains('bored') ||
        name.contains('sleepy') ||
        name.contains('burnout')) {
      return SaatyMood.bored;
    }
    if (name.contains('done') ||
        name.contains('chest') ||
        name.contains('fire') ||
        name.contains('streak') ||
        name.contains('celebrate')) {
      return SaatyMood.celebrating;
    }
    if (name.contains('break') || name.contains('relax')) {
      return SaatyMood.relaxed;
    }
    return SaatyMood.confident;
  }

  String _resolveAccessory() {
    final raw = widget.accessoryKey.isNotEmpty
        ? widget.accessoryKey
        : widget._legacyAccessory;
    if (raw == 'crown' || raw == '👑') return 'crown';
    if (raw == 'visor' || raw == '😎') return 'visor';
    if (raw == 'halo' || raw == '🎉') return 'halo';
    final name = widget.assetName.toLowerCase();
    if (name.contains('crown')) return 'crown';
    if (name.contains('visor')) return 'visor';
    if (name.contains('halo')) return 'halo';
    return '';
  }

  void _handleTap() {
    if (!widget.interactive) return;
    HapticService.medium();
    SoundService.bellRing();
    _tapCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final mood = _resolveMood();
    final accessory = _resolveAccessory();
    final content = SizedBox(
      width: widget.size,
      height: widget.size,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([_ctrl, _tapCtrl]),
          builder: (_, __) {
            final tapT = _tapCtrl.isAnimating ? _tapCtrl.value : 0.0;
            final tapBounce =
                tapT > 0 ? -math.sin(tapT * math.pi) * 0.09 : 0.0;
            final tapBell = tapT > 0 ? (1.0 - tapT) : 0.0;

            return CustomPaint(
              size: Size(widget.size, widget.size),
              painter: _SaatyRigPainter(
                timeSec: _elapsedSec,
                defaultMood: mood,
                accessory: accessory,
                rigOverride: widget.rigOverride,
                tapBounce: tapBounce,
                tapBell: tapBell,
              ),
            );
          },
        ),
      ),
    );

    if (!widget.interactive) return content;
    return GestureDetector(
      onTap: _handleTap,
      behavior: HitTestBehavior.opaque,
      child: content,
    );
  }
}

class _SaatyRigPainter extends CustomPainter {
  final double timeSec;
  final SaatyMood defaultMood;
  final String accessory;
  final SaatyRigPose? rigOverride;
  final double tapBounce;
  final double tapBell;

  _SaatyRigPainter({
    required this.timeSec,
    required this.defaultMood,
    required this.accessory,
    required this.rigOverride,
    required this.tapBounce,
    required this.tapBell,
  });

  // Authentic Lineless Duolingo Saaty Palette (Zero black outlines, zero blush)
  static const _tealMain = Color(0xFF14B8A6);
  static const _tealMid = Color(0xFF0D9488);
  static const _tealDeep = Color(0xFF0F766E);
  static const _tealHighlight = Color(0xFF5EEAD4);
  static const _goldBright = Color(0xFFFFC800);
  static const _goldDeep = Color(0xFFF59E0B);
  static const _goldLight = Color(0xFFFFE57F);
  static const _faceWhite = Color(0xFFF8FAFC);
  static const _faceRim = Color(0xFFE2E8F0);
  static const _inkDark = Color(0xFF0F172A);
  static const _inkSlate = Color(0xFF334155);
  static const _cyanVisor = Color(0xFF22D3EE);
  static const _coralHand = Color(0xFFFF4B4B);
  static const _sweatBlue = Color(0xFF38BDF8);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final cx = size.width / 2;
    final cy = size.height / 2 + s * 0.05;

    final rig = rigOverride;
    final mood = rig?.mood ?? defaultMood;

    // Natural autonomous breathing, blinking & pupil micro-tracking
    final breath = math.sin(timeSec * 3.2);
    final fastWave = math.sin(timeSec * 11.0);
    final blinkCycle = timeSec % 3.8;
    final autoBlink =
        (blinkCycle > 3.64 && blinkCycle < 3.78) ? math.sin(((blinkCycle - 3.64) / 0.14) * math.pi) : 0.0;
    final blink = rig != null ? rig.blink.clamp(0.0, 1.0) : autoBlink;

    final autoJump = switch (mood) {
      SaatyMood.celebrating => -math.sin(timeSec * 6.5).abs() * 0.065,
      SaatyMood.panicked => -math.sin(timeSec * 14.0).abs() * 0.025,
      SaatyMood.bored => 0.012,
      _ => breath * 0.016,
    };
    final jumpY = ((rig?.jumpY ?? autoJump) + tapBounce) * s;

    final autoTilt = switch (mood) {
      SaatyMood.celebrating => math.sin(timeSec * 6.5) * 0.08,
      SaatyMood.panicked => math.sin(timeSec * 22.0) * 0.05,
      SaatyMood.bored => -0.05,
      SaatyMood.relaxed => math.sin(timeSec * 2.0) * 0.04,
      _ => breath * 0.024,
    };
    final tilt = rig?.tilt ?? autoTilt;

    final squash = rig?.squash ?? (breath * 0.022);
    final scaleX = 1.0 + squash;
    final scaleY = 1.0 - squash;

    final bellShake = math.max(
      rig?.bellShake ??
          (mood == SaatyMood.celebrating
              ? 0.65
              : (mood == SaatyMood.panicked ? 0.9 : 0.0)),
      tapBell,
    );
    final visorDrop = rig?.visorDrop ??
        ((accessory == 'visor' || mood == SaatyMood.focused) ? 1.0 : 0.0);
    final crownDrop = rig?.crownDrop ?? (accessory == 'crown' ? 1.0 : 0.0);
    final sweatDrop =
        rig?.sweatDrop ?? (mood == SaatyMood.panicked ? 1.0 : 0.0);
    final handSpeed = rig?.handSpeed ??
        (mood == SaatyMood.panicked
            ? -8.0
            : (mood == SaatyMood.focused ? 2.4 : 1.0));

    final pupilX =
        rig?.pupilX ?? (mood == SaatyMood.bored ? 0.35 : math.sin(timeSec * 1.3) * 0.22);
    final pupilY =
        rig?.pupilY ?? (mood == SaatyMood.bored ? -0.25 : math.cos(timeSec * 0.9) * 0.12);

    // 1. Grounded soft floor shadow
    final shadowScale = (1.0 + jumpY / (s * 0.25)).clamp(0.65, 1.12);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, cy + s * 0.405),
        width: s * 0.54 * shadowScale,
        height: s * 0.095 * shadowScale,
      ),
      Paint()..color = const Color(0xFF0F172A).withOpacity(0.16),
    );

    canvas.save();
    canvas.translate(cx, cy + jumpY);
    canvas.rotate(tilt);
    canvas.scale(scaleX, scaleY);

    final bodyR = s * 0.305;

    // 2. Halo accessory (behind character)
    if (accessory == 'halo') {
      final haloY = -bodyR * 1.48 + math.sin(timeSec * 4.0) * s * 0.012;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(0, haloY),
          width: bodyR * 1.08,
          height: bodyR * 0.26,
        ),
        Paint()
          ..color = _goldBright
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.032,
      );
    }

    // 3. Golden Shoes (articulated kicking / grounded stance)
    _drawShoes(canvas, bodyR, mood, timeSec);

    // 4. Twin Golden Alarm Bells + Top Button + Ringing Arcs
    _drawTwinBells(canvas, bodyR, bellShake, fastWave);

    // 5. Articulated Teal Arms (behind/beside body depending on pose)
    _drawArms(canvas, bodyR, mood, timeSec);

    // 6. Main Lineless Teal Geometric Clock Body
    final bodyRect = Rect.fromCircle(center: Offset.zero, radius: bodyR);
    canvas.drawCircle(Offset.zero, bodyR, Paint()..color = _tealMain);

    // Flat geometric bottom crescent shadow (Duolingo cel-shade)
    canvas.save();
    canvas.clipPath(Path()..addOval(bodyRect));
    canvas.drawCircle(
      Offset(-bodyR * 0.12, -bodyR * 0.16),
      bodyR * 0.98,
      Paint()..color = _tealMain,
    );
    final crescentPath = Path()
      ..addOval(bodyRect)
      ..addOval(
        Rect.fromCircle(
          center: Offset(-bodyR * 0.10, -bodyR * 0.14),
          radius: bodyR * 0.98,
        ),
      );
    crescentPath.fillType = PathFillType.evenOdd;
    canvas.drawPath(crescentPath, Paint()..color = _tealMid);

    // Subtle top-left specular highlight pill
    canvas.save();
    canvas.translate(-bodyR * 0.48, -bodyR * 0.54);
    canvas.rotate(-0.62);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: bodyR * 0.34,
          height: bodyR * 0.11,
        ),
        Radius.circular(bodyR * 0.06),
      ),
      Paint()..color = _tealHighlight.withOpacity(0.55),
    );
    canvas.restore();
    canvas.restore();

    // 7. Off-White Clock Face + Inner Bezel + 12/3/6/9 Tick Marks
    final faceR = bodyR * 0.785;
    canvas.drawCircle(Offset.zero, faceR, Paint()..color = _faceRim);
    canvas.drawCircle(
      Offset(0, bodyR * 0.025),
      faceR * 0.955,
      Paint()..color = _faceWhite,
    );

    final tickPaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = bodyR * 0.055
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      final r1 = faceR * 0.78;
      final r2 = faceR * 0.89;
      canvas.drawLine(
        Offset(math.cos(a) * r1, math.sin(a) * r1),
        Offset(math.cos(a) * r2, math.sin(a) * r2),
        tickPaint,
      );
    }

    // 8. Rotating / Reversing Clock Hands (subtle background behind face features)
    _drawClockHands(canvas, faceR, timeSec, handSpeed);

    // 9. Expressive Eyes, Pupils, Blinking Eyelids & Eyebrows
    _drawEyesAndBrows(canvas, faceR, mood, blink, pupilX, pupilY);

    // 10. Expressive Duolingo Mouth
    _drawMouth(canvas, faceR, mood, timeSec);

    // 11. Sliding Cyan Focus Visor
    if (visorDrop > 0.01) {
      _drawFocusVisor(canvas, faceR, visorDrop);
    }

    // 12. Animated Panic Sweat Drop
    if (sweatDrop > 0.01) {
      final dropY = -faceR * 0.56 + ((timeSec * 1.4) % 1.0) * faceR * 0.34;
      final dropAlpha = (1.0 - ((timeSec * 1.4) % 1.0)) * sweatDrop;
      final dp = Path()
        ..moveTo(faceR * 0.68, dropY - faceR * 0.14)
        ..quadraticBezierTo(
          faceR * 0.80,
          dropY + faceR * 0.04,
          faceR * 0.68,
          dropY + faceR * 0.10,
        )
        ..quadraticBezierTo(
          faceR * 0.56,
          dropY + faceR * 0.04,
          faceR * 0.68,
          dropY - faceR * 0.14,
        );
      canvas.drawPath(
        dp,
        Paint()..color = _sweatBlue.withOpacity(dropAlpha.clamp(0.0, 1.0)),
      );
    }

    // 13. Dropping Golden Crown Accessory
    if (crownDrop > 0.01) {
      _drawGoldenCrown(canvas, bodyR, crownDrop);
    }

    canvas.restore();
  }

  void _drawShoes(Canvas canvas, double r, SaatyMood mood, double t) {
    final kickL = mood == SaatyMood.celebrating
        ? math.sin(t * 13.0) * 0.25
        : (mood == SaatyMood.panicked ? math.sin(t * 20.0) * 0.18 : 0.0);
    final kickR = -kickL;

    void drawOneShoe(double x, double angle) {
      canvas.save();
      canvas.translate(x, r * 1.04);
      canvas.rotate(angle);
      // Little teal leg stub
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(0, -r * 0.12),
            width: r * 0.16,
            height: r * 0.24,
          ),
          Radius.circular(r * 0.08),
        ),
        Paint()..color = _tealDeep,
      );
      // Golden rounded shoe
      final shoeRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x > 0 ? r * 0.05 : -r * 0.05, r * 0.04),
          width: r * 0.36,
          height: r * 0.20,
        ),
        Radius.circular(r * 0.10),
      );
      canvas.drawRRect(shoeRect, Paint()..color = _goldDeep);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x > 0 ? r * 0.04 : -r * 0.04, r * 0.01),
            width: r * 0.34,
            height: r * 0.14,
          ),
          Radius.circular(r * 0.07),
        ),
        Paint()..color = _goldBright,
      );
      canvas.restore();
    }

    drawOneShoe(-r * 0.36, kickL);
    drawOneShoe(r * 0.36, kickR);
  }

  void _drawTwinBells(Canvas canvas, double r, double shake, double wave) {
    final jitter = shake * wave * 0.18;

    // Center top snooze button
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, -r * 1.06),
          width: r * 0.12,
          height: r * 0.18,
        ),
        Radius.circular(r * 0.04),
      ),
      Paint()..color = _tealDeep,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, -r * 1.15),
          width: r * 0.34,
          height: r * 0.13,
        ),
        Radius.circular(r * 0.065),
      ),
      Paint()..color = _goldBright,
    );

    void drawBell(double side) {
      canvas.save();
      canvas.translate(side * r * 0.72, -r * 0.76);
      canvas.rotate(side * 0.68 + jitter * side);
      // Stem
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(0, r * 0.14),
            width: r * 0.13,
            height: r * 0.22,
          ),
          Radius.circular(r * 0.05),
        ),
        Paint()..color = _tealDeep,
      );
      // Bell dome
      final domeRect = Rect.fromCenter(
        center: Offset(0, -r * 0.02),
        width: r * 0.62,
        height: r * 0.52,
      );
      final domePath = Path()
        ..arcTo(domeRect, math.pi, math.pi, false)
        ..close();
      canvas.drawPath(domePath, Paint()..color = _goldDeep);
      final hiRect = Rect.fromCenter(
        center: Offset(-side * r * 0.03, -r * 0.04),
        width: r * 0.56,
        height: r * 0.44,
      );
      final hiPath = Path()
        ..arcTo(hiRect, math.pi, math.pi, false)
        ..close();
      canvas.drawPath(hiPath, Paint()..color = _goldBright);
      // Specular dot
      canvas.drawCircle(
        Offset(-side * r * 0.12, -r * 0.14),
        r * 0.055,
        Paint()..color = _goldLight,
      );

      // Ringing sound arcs when bellShake > 0.1
      if (shake > 0.1) {
        final arcPaint = Paint()
          ..color = _goldBright.withOpacity((shake * 0.9).clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.065
          ..strokeCap = StrokeCap.round;
        for (int i = 1; i <= 2; i++) {
          final rad = r * (0.38 + i * 0.14);
          canvas.drawArc(
            Rect.fromCircle(center: Offset(0, -r * 0.08), radius: rad),
            -math.pi * 0.78,
            math.pi * 0.56,
            false,
            arcPaint,
          );
        }
      }
      canvas.restore();
    }

    drawBell(-1);
    drawBell(1);
  }

  void _drawArms(Canvas canvas, double r, SaatyMood mood, double t) {
    final armPaint = Paint()
      ..color = _tealDeep
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.19
      ..strokeCap = StrokeCap.round;
    final handPaint = Paint()..color = _tealMain;

    void drawArm(double side, Offset start, Offset ctrl, Offset end) {
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, end.dx, end.dy);
      canvas.drawPath(path, armPaint);
      canvas.drawCircle(end, r * 0.115, handPaint);
    }

    switch (mood) {
      case SaatyMood.celebrating:
        final cheerWave = math.sin(t * 11.0) * r * 0.08;
        drawArm(
          -1,
          Offset(-r * 0.90, -r * 0.05),
          Offset(-r * 1.24, -r * 0.34),
          Offset(-r * 1.15, -r * 0.72 + cheerWave),
        );
        drawArm(
          1,
          Offset(r * 0.90, -r * 0.05),
          Offset(r * 1.24, -r * 0.34),
          Offset(r * 1.15, -r * 0.72 - cheerWave),
        );
        break;
      case SaatyMood.panicked:
        final flail = math.sin(t * 22.0) * r * 0.10;
        drawArm(
          -1,
          Offset(-r * 0.90, 0),
          Offset(-r * 1.22, -r * 0.18),
          Offset(-r * 1.06, -r * 0.55 + flail),
        );
        drawArm(
          1,
          Offset(r * 0.90, 0),
          Offset(r * 1.22, -r * 0.18),
          Offset(r * 1.06, -r * 0.55 - flail),
        );
        break;
      case SaatyMood.bored:
        drawArm(
          -1,
          Offset(-r * 0.90, r * 0.12),
          Offset(-r * 1.16, r * 0.35),
          Offset(-r * 0.88, r * 0.55),
        );
        drawArm(
          1,
          Offset(r * 0.90, r * 0.12),
          Offset(r * 1.16, r * 0.35),
          Offset(r * 0.88, r * 0.55),
        );
        break;
      case SaatyMood.focused:
        drawArm(
          -1,
          Offset(-r * 0.90, r * 0.08),
          Offset(-r * 1.18, r * 0.20),
          Offset(-r * 1.04, r * 0.42),
        );
        drawArm(
          1,
          Offset(r * 0.90, r * 0.08),
          Offset(r * 1.18, r * 0.20),
          Offset(r * 1.04, r * 0.42),
        );
        break;
      case SaatyMood.relaxed:
      case SaatyMood.confident:
        final wave = math.sin(t * 4.5) * r * 0.07;
        // Left arm on hip
        drawArm(
          -1,
          Offset(-r * 0.90, r * 0.06),
          Offset(-r * 1.22, r * 0.28),
          Offset(-r * 0.94, r * 0.48),
        );
        // Right arm friendly wave
        drawArm(
          1,
          Offset(r * 0.90, 0),
          Offset(r * 1.22, -r * 0.10),
          Offset(r * 1.18, -r * 0.42 + wave),
        );
        break;
    }
  }

  void _drawClockHands(Canvas canvas, double faceR, double t, double speed) {
    final minAngle = (t * 0.65 * speed) - math.pi / 2;
    final hrAngle = (t * 0.12 * speed) - math.pi / 4;

    // Subtle geometric hands behind eyes so face stays crystal clear
    final hrPaint = Paint()
      ..color = _inkSlate.withOpacity(0.18)
      ..strokeWidth = faceR * 0.085
      ..strokeCap = StrokeCap.round;
    final minPaint = Paint()
      ..color = _coralHand.withOpacity(0.32)
      ..strokeWidth = faceR * 0.06
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset.zero,
      Offset(math.cos(hrAngle) * faceR * 0.42, math.sin(hrAngle) * faceR * 0.42),
      hrPaint,
    );
    canvas.drawLine(
      Offset.zero,
      Offset(math.cos(minAngle) * faceR * 0.64, math.sin(minAngle) * faceR * 0.64),
      minPaint,
    );
    canvas.drawCircle(
      Offset.zero,
      faceR * 0.065,
      Paint()..color = _inkSlate.withOpacity(0.22),
    );
  }

  void _drawEyesAndBrows(
    Canvas canvas,
    double faceR,
    SaatyMood mood,
    double blink,
    double pupilX,
    double pupilY,
  ) {
    final eyeY = -faceR * 0.08;
    final eyeOffsetX = faceR * 0.30;
    final eyeW = faceR * 0.27;
    final eyeH =
        mood == SaatyMood.panicked ? faceR * 0.34 : faceR * 0.30;

    void drawEye(double side) {
      final ex = side * eyeOffsetX;
      if (mood == SaatyMood.celebrating || mood == SaatyMood.relaxed) {
        // Joyful / relaxed upward curved happy eyes
        final arcPaint = Paint()
          ..color = _inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = faceR * 0.095
          ..strokeCap = StrokeCap.round;
        final path = Path()
          ..moveTo(ex - eyeW * 0.55, eyeY + eyeH * 0.14)
          ..quadraticBezierTo(
            ex,
            eyeY - eyeH * 0.44,
            ex + eyeW * 0.55,
            eyeY + eyeH * 0.14,
          );
        canvas.drawPath(path, arcPaint);
        return;
      }

      final openFactor = (1.0 - blink).clamp(0.06, 1.0);
      final curH = eyeH * openFactor;
      final eyeRect = Rect.fromCenter(
        center: Offset(ex, eyeY),
        width: eyeW,
        height: curH,
      );

      // Crisp dark sclera/iris oval (Duolingo geometric style)
      canvas.drawOval(eyeRect, Paint()..color = _inkDark);

      // Tracking bright geometric pupil highlight (only when open)
      if (openFactor > 0.35) {
        final px = ex + pupilX * eyeW * 0.16;
        final py = eyeY + pupilY * curH * 0.16;
        final dotR =
            mood == SaatyMood.panicked ? eyeW * 0.18 : eyeW * 0.24;
        canvas.drawCircle(
          Offset(px - eyeW * 0.10, py - curH * 0.12),
          dotR,
          Paint()..color = Colors.white,
        );
      }

      // Bored half-closed flat geometric eyelid
      if (mood == SaatyMood.bored) {
        canvas.drawRect(
          Rect.fromLTWH(
            ex - eyeW * 0.6,
            eyeY - eyeH * 0.58,
            eyeW * 1.2,
            eyeH * 0.48,
          ),
          Paint()..color = _faceWhite,
        );
      }
    }

    drawEye(-1);
    drawEye(1);

    // Expressive Duolingo eyebrows
    final browPaint = Paint()
      ..color = _tealDeep
      ..strokeWidth = faceR * 0.09
      ..strokeCap = StrokeCap.round;

    switch (mood) {
      case SaatyMood.focused:
        canvas.drawLine(
          Offset(-eyeOffsetX - eyeW * 0.45, eyeY - eyeH * 0.72),
          Offset(-eyeOffsetX + eyeW * 0.48, eyeY - eyeH * 0.50),
          browPaint,
        );
        canvas.drawLine(
          Offset(eyeOffsetX + eyeW * 0.45, eyeY - eyeH * 0.72),
          Offset(eyeOffsetX - eyeW * 0.48, eyeY - eyeH * 0.50),
          browPaint,
        );
        break;
      case SaatyMood.panicked:
        canvas.drawLine(
          Offset(-eyeOffsetX - eyeW * 0.45, eyeY - eyeH * 0.55),
          Offset(-eyeOffsetX + eyeW * 0.45, eyeY - eyeH * 0.85),
          browPaint,
        );
        canvas.drawLine(
          Offset(eyeOffsetX + eyeW * 0.45, eyeY - eyeH * 0.55),
          Offset(eyeOffsetX - eyeW * 0.45, eyeY - eyeH * 0.85),
          browPaint,
        );
        break;
      case SaatyMood.bored:
        canvas.drawLine(
          Offset(-eyeOffsetX - eyeW * 0.50, eyeY - eyeH * 0.26),
          Offset(-eyeOffsetX + eyeW * 0.50, eyeY - eyeH * 0.26),
          browPaint,
        );
        canvas.drawLine(
          Offset(eyeOffsetX - eyeW * 0.50, eyeY - eyeH * 0.26),
          Offset(eyeOffsetX + eyeW * 0.50, eyeY - eyeH * 0.26),
          browPaint,
        );
        break;
      case SaatyMood.confident:
        // Confident raised right brow smirk!
        canvas.drawLine(
          Offset(-eyeOffsetX - eyeW * 0.42, eyeY - eyeH * 0.72),
          Offset(-eyeOffsetX + eyeW * 0.42, eyeY - eyeH * 0.72),
          browPaint,
        );
        canvas.drawLine(
          Offset(eyeOffsetX - eyeW * 0.42, eyeY - eyeH * 0.84),
          Offset(eyeOffsetX + eyeW * 0.44, eyeY - eyeH * 0.76),
          browPaint,
        );
        break;
      case SaatyMood.celebrating:
      case SaatyMood.relaxed:
        break;
    }
  }

  void _drawMouth(Canvas canvas, double faceR, SaatyMood mood, double t) {
    final my = faceR * 0.34;
    final strokePaint = Paint()
      ..color = _inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = faceR * 0.085
      ..strokeCap = StrokeCap.round;

    switch (mood) {
      case SaatyMood.celebrating:
        // Open joyful D-smile
        final smilePath = Path()
          ..moveTo(-faceR * 0.26, my - faceR * 0.05)
          ..lineTo(faceR * 0.26, my - faceR * 0.05)
          ..quadraticBezierTo(
            faceR * 0.24,
            my + faceR * 0.28,
            0,
            my + faceR * 0.28,
          )
          ..quadraticBezierTo(
            -faceR * 0.24,
            my + faceR * 0.28,
            -faceR * 0.26,
            my - faceR * 0.05,
          );
        canvas.drawPath(smilePath, Paint()..color = _inkDark);
        // Little coral tongue
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(0, my + faceR * 0.19),
            width: faceR * 0.24,
            height: faceR * 0.12,
          ),
          Paint()..color = _coralHand,
        );
        break;
      case SaatyMood.panicked:
        // Wavy panicked O-mouth
        final jitter = math.sin(t * 24.0) * faceR * 0.02;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(0, my + faceR * 0.04 + jitter),
            width: faceR * 0.22,
            height: faceR * 0.28,
          ),
          Paint()..color = _inkDark,
        );
        break;
      case SaatyMood.bored:
        // Flat unimpressed line
        canvas.drawLine(
          Offset(-faceR * 0.18, my + faceR * 0.04),
          Offset(faceR * 0.18, my + faceR * 0.02),
          strokePaint,
        );
        break;
      case SaatyMood.focused:
        // Determined short slight smirk
        final p = Path()
          ..moveTo(-faceR * 0.14, my + faceR * 0.04)
          ..quadraticBezierTo(0, my + faceR * 0.08, faceR * 0.16, my - faceR * 0.02);
        canvas.drawPath(p, strokePaint);
        break;
      case SaatyMood.relaxed:
      case SaatyMood.confident:
        // Confident witty Duolingo smile
        final p = Path()
          ..moveTo(-faceR * 0.22, my - faceR * 0.02)
          ..quadraticBezierTo(0, my + faceR * 0.22, faceR * 0.24, my - faceR * 0.06);
        canvas.drawPath(p, strokePaint);
        break;
    }
  }

  void _drawFocusVisor(Canvas canvas, double faceR, double drop) {
    final ease = Curves.easeOutBack.transform(drop.clamp(0.0, 1.0));
    final vy = -faceR * 0.85 + ease * faceR * 0.77;
    final visorRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, vy),
        width: faceR * 1.48,
        height: faceR * 0.44,
      ),
      Radius.circular(faceR * 0.20),
    );
    canvas.drawRRect(
      visorRect,
      Paint()..color = const Color(0xFF0891B2).withOpacity(0.76 * drop.clamp(0.0, 1.0)),
    );
    canvas.drawRRect(
      visorRect,
      Paint()
        ..color = _cyanVisor.withOpacity(0.95 * drop.clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = faceR * 0.06,
    );
    // Diagonal visor sheen
    canvas.save();
    canvas.clipRRect(visorRect);
    final sheen = Path()
      ..moveTo(-faceR * 0.35, vy - faceR * 0.30)
      ..lineTo(-faceR * 0.12, vy - faceR * 0.30)
      ..lineTo(-faceR * 0.36, vy + faceR * 0.30)
      ..lineTo(-faceR * 0.59, vy + faceR * 0.30)
      ..close();
    canvas.drawPath(
      sheen,
      Paint()..color = Colors.white.withOpacity(0.35 * drop.clamp(0.0, 1.0)),
    );
    canvas.restore();
  }

  void _drawGoldenCrown(Canvas canvas, double bodyR, double drop) {
    final ease = Curves.bounceOut.transform(drop.clamp(0.0, 1.0));
    final cy = -bodyR * 1.85 + ease * bodyR * 0.62;
    canvas.save();
    canvas.translate(0, cy);
    final w = bodyR * 0.86;
    final h = bodyR * 0.46;
    final path = Path()
      ..moveTo(-w * 0.46, h * 0.5)
      ..lineTo(-w * 0.52, -h * 0.35)
      ..lineTo(-w * 0.20, h * 0.02)
      ..lineTo(0, -h * 0.52)
      ..lineTo(w * 0.20, h * 0.02)
      ..lineTo(w * 0.52, -h * 0.35)
      ..lineTo(w * 0.46, h * 0.5)
      ..close();
    canvas.drawPath(path, Paint()..color = _goldBright);
    // Crown base band
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(0, h * 0.44), width: w * 0.94, height: h * 0.22),
        Radius.circular(h * 0.10),
      ),
      Paint()..color = _goldDeep,
    );
    // Ruby gem in center
    canvas.drawCircle(
      Offset(0, h * 0.18),
      h * 0.12,
      Paint()..color = _coralHand,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SaatyRigPainter oldDelegate) => true;
}
