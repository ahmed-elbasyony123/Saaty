import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';

/// 14 expressive animated moods supported by the V2 Lineless Duolingo Rigged
/// Vector Saaty puppet.
enum SaatyMood {
  confident,
  focused,
  panicked,
  bored,
  celebrating,
  relaxed,
  // 8 brand-new rich animated variations:
  sleeping,
  thinking,
  proud,
  listening,
  stretching,
  strictGuard,
  party,
  detective,
}

/// Arabic display metadata for each [SaatyMood] (used in the 14-mood gallery).
extension SaatyMoodMeta on SaatyMood {
  String get arabicLabel => switch (this) {
        SaatyMood.confident => 'واثق ومرحّب',
        SaatyMood.focused => 'مركّز في الجلسة',
        SaatyMood.panicked => 'مرعوب (إنقاذ السلسلة)',
        SaatyMood.bored => 'زهقان ومستنيك',
        SaatyMood.celebrating => 'محتفل بالنصر',
        SaatyMood.relaxed => 'رايق وهادي',
        SaatyMood.sleeping => 'نايم (Zzz)',
        SaatyMood.thinking => 'بيفكر ومحلل',
        SaatyMood.proud => 'فخور بإنجازك',
        SaatyMood.listening => 'بيسمع يومياتك',
        SaatyMood.stretching => 'تمدّد واستراحة',
        SaatyMood.strictGuard => 'حارس الوضع الصارم',
        SaatyMood.party => 'حفلة ومكافآت',
        SaatyMood.detective => 'محقق وباحث',
      };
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

/// V2 Authentic Lineless Duolingo-style Rigged Vector Mascot ("ساعو" — Saaty)
/// with 14 distinct 60fps animated variations.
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
    if (name.contains('sleep') || name.contains('burnout') || name.contains('night')) {
      return SaatyMood.sleeping;
    }
    if (name.contains('think') || name.contains('insight') || name.contains('sync')) {
      return SaatyMood.thinking;
    }
    if (name.contains('proud') || name.contains('hero')) {
      return SaatyMood.proud;
    }
    if (name.contains('listen') || name.contains('journal') || name.contains('voice')) {
      return SaatyMood.listening;
    }
    if (name.contains('stretch') || name.contains('break') || name.contains('relax')) {
      return SaatyMood.stretching;
    }
    if (name.contains('strict') || name.contains('guard') || name.contains('visor') || name.contains('lock')) {
      return SaatyMood.strictGuard;
    }
    if (name.contains('party') || name.contains('shop')) {
      return SaatyMood.party;
    }
    if (name.contains('detective') || name.contains('search') || name.contains('empty')) {
      return SaatyMood.detective;
    }
    if (name.contains('focus') || name.contains('zen')) {
      return SaatyMood.focused;
    }
    if (name.contains('nudge') || name.contains('worried') || name.contains('panic')) {
      return SaatyMood.panicked;
    }
    if (name.contains('sad') || name.contains('bored')) {
      return SaatyMood.bored;
    }
    if (name.contains('done') || name.contains('chest') || name.contains('fire') || name.contains('streak') || name.contains('celebrate')) {
      return SaatyMood.celebrating;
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
  static const _purpleParty = Color(0xFFA855F7);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final cx = size.width / 2;
    final cy = size.height / 2 + s * 0.05;

    final rig = rigOverride;
    final mood = rig?.mood ?? defaultMood;

    // Autonomous breathing, blinking & pupil tracking per mood
    final breath = math.sin(timeSec * (mood == SaatyMood.sleeping ? 1.8 : 3.2));
    final fastWave = math.sin(timeSec * 11.0);
    final blinkCycle = timeSec % 3.8;
    final autoBlink = (blinkCycle > 3.64 && blinkCycle < 3.78)
        ? math.sin(((blinkCycle - 3.64) / 0.14) * math.pi)
        : 0.0;
    final blink = rig != null ? rig.blink.clamp(0.0, 1.0) : autoBlink;

    final autoJump = switch (mood) {
      SaatyMood.celebrating => -math.sin(timeSec * 6.5).abs() * 0.065,
      SaatyMood.party => -math.sin(timeSec * 8.5).abs() * 0.075,
      SaatyMood.panicked => -math.sin(timeSec * 14.0).abs() * 0.025,
      SaatyMood.proud => -math.sin(timeSec * 3.8).abs() * 0.028,
      SaatyMood.stretching => -math.sin(timeSec * 2.4).abs() * 0.032,
      SaatyMood.sleeping => breath * 0.008,
      SaatyMood.bored => 0.012,
      _ => breath * 0.016,
    };
    final jumpY = ((rig?.jumpY ?? autoJump) + tapBounce) * s;

    final autoTilt = switch (mood) {
      SaatyMood.celebrating => math.sin(timeSec * 6.5) * 0.08,
      SaatyMood.party => math.sin(timeSec * 8.5) * 0.11,
      SaatyMood.panicked => math.sin(timeSec * 22.0) * 0.05,
      SaatyMood.sleeping => 0.09 + breath * 0.02,
      SaatyMood.thinking => -0.09 + breath * 0.015,
      SaatyMood.detective => 0.06 + math.sin(timeSec * 2.2) * 0.05,
      SaatyMood.listening => -0.06 + math.sin(timeSec * 3.0) * 0.025,
      SaatyMood.stretching => math.sin(timeSec * 2.4) * 0.07,
      SaatyMood.bored => -0.05,
      SaatyMood.relaxed => math.sin(timeSec * 2.0) * 0.04,
      SaatyMood.strictGuard => 0.0,
      _ => breath * 0.024,
    };
    final tilt = rig?.tilt ?? autoTilt;

    final autoSquash = switch (mood) {
      SaatyMood.sleeping => breath * 0.042,
      SaatyMood.stretching => -math.sin(timeSec * 2.4).abs() * 0.055,
      SaatyMood.party => math.sin(timeSec * 8.5) * 0.04,
      _ => breath * 0.022,
    };
    final squash = rig?.squash ?? autoSquash;
    final scaleX = 1.0 + squash;
    final scaleY = 1.0 - squash;

    final bellShake = math.max(
      rig?.bellShake ??
          switch (mood) {
            SaatyMood.celebrating => 0.65,
            SaatyMood.party => 0.85,
            SaatyMood.panicked => 0.90,
            _ => 0.0,
          },
      tapBell,
    );
    final visorDrop = rig?.visorDrop ??
        ((accessory == 'visor' ||
                mood == SaatyMood.focused ||
                mood == SaatyMood.strictGuard)
            ? 1.0
            : 0.0);
    final crownDrop = rig?.crownDrop ?? (accessory == 'crown' ? 1.0 : 0.0);
    final sweatDrop =
        rig?.sweatDrop ?? (mood == SaatyMood.panicked ? 1.0 : 0.0);
    final handSpeed = rig?.handSpeed ??
        switch (mood) {
          SaatyMood.panicked => -8.0,
          SaatyMood.focused => 2.4,
          SaatyMood.strictGuard => 3.0,
          SaatyMood.party => 5.0,
          SaatyMood.sleeping => 0.15,
          SaatyMood.thinking => 0.45,
          _ => 1.0,
        };

    final pupilX = rig?.pupilX ??
        switch (mood) {
          SaatyMood.bored => 0.35,
          SaatyMood.thinking => 0.55,
          SaatyMood.detective => math.sin(timeSec * 2.6) * 0.65,
          SaatyMood.listening => -0.35,
          _ => math.sin(timeSec * 1.3) * 0.22,
        };
    final pupilY = rig?.pupilY ??
        switch (mood) {
          SaatyMood.bored => -0.25,
          SaatyMood.thinking => -0.55,
          SaatyMood.detective => 0.10,
          _ => math.cos(timeSec * 0.9) * 0.12,
        };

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

    // 2. Background Aura / Props (Strict Guard shield aura, Proud stars, Party confetti)
    _drawBackProps(canvas, bodyR, mood, timeSec);

    // 3. Halo accessory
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

    // 4. Golden Shoes
    _drawShoes(canvas, bodyR, mood, timeSec);

    // 5. Twin Golden Alarm Bells + Top Button + Ringing Arcs
    _drawTwinBells(canvas, bodyR, bellShake, fastWave);

    // 6. Articulated Teal Arms
    _drawArms(canvas, bodyR, mood, timeSec);

    // 7. Main Lineless Teal Geometric Clock Body
    final bodyRect = Rect.fromCircle(center: Offset.zero, radius: bodyR);
    canvas.drawCircle(Offset.zero, bodyR, Paint()..color = _tealMain);

    canvas.save();
    canvas.clipPath(Path()..addOval(bodyRect));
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

    // 8. Off-White Clock Face + Inner Bezel + Ticks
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
      canvas.drawLine(
        Offset(math.cos(a) * faceR * 0.78, math.sin(a) * faceR * 0.78),
        Offset(math.cos(a) * faceR * 0.89, math.sin(a) * faceR * 0.89),
        tickPaint,
      );
    }

    // 9. Clock Hands
    _drawClockHands(canvas, faceR, timeSec, handSpeed);

    // 10. Expressive Eyes, Pupils, Blinking Eyelids & Eyebrows
    _drawEyesAndBrows(canvas, faceR, mood, blink, pupilX, pupilY);

    // 11. Expressive Duolingo Mouth
    _drawMouth(canvas, faceR, mood, timeSec);

    // 12. Sliding Cyan/Amber Visor
    if (visorDrop > 0.01) {
      _drawFocusVisor(canvas, faceR, visorDrop, mood == SaatyMood.strictGuard);
    }

    // 13. Animated Panic Sweat Drop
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

    // 14. Dropping Golden Crown
    if (crownDrop > 0.01) {
      _drawGoldenCrown(canvas, bodyR, crownDrop);
    }

    // 15. Foreground Mood Props (Zzz, Lightbulb, Sound waves, Steam, Magnifying glass)
    _drawFrontProps(canvas, bodyR, mood, timeSec);

    canvas.restore();
  }

  void _drawBackProps(Canvas canvas, double r, SaatyMood mood, double t) {
    if (mood == SaatyMood.strictGuard) {
      // Pulsing security shield ring behind Strict Guard Saaty
      final pulse = 0.5 + 0.5 * math.sin(t * 5.0);
      canvas.drawCircle(
        Offset.zero,
        r * (1.28 + pulse * 0.07),
        Paint()
          ..color = const Color(0xFFEF4444).withOpacity(0.14 + pulse * 0.08),
      );
      canvas.drawCircle(
        Offset.zero,
        r * 1.24,
        Paint()
          ..color = const Color(0xFFF59E0B).withOpacity(0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.06,
      );
    } else if (mood == SaatyMood.proud) {
      // Orbiting golden achievement stars
      for (int i = 0; i < 4; i++) {
        final a = t * 1.6 + i * (math.pi / 2);
        final sx = math.cos(a) * r * 1.32;
        final sy = math.sin(a) * r * 0.95 - r * 0.25;
        _drawMiniStar(canvas, Offset(sx, sy), r * 0.14, _goldBright);
      }
    } else if (mood == SaatyMood.party) {
      // Colorful popping confetti & sparkles
      const colors = [_goldBright, _coralHand, _cyanVisor, _purpleParty];
      for (int i = 0; i < 8; i++) {
        final p = (t * 0.9 + i * 0.14) % 1.0;
        final a = i * (math.pi / 4) + t * 0.5;
        final dist = r * (0.95 + p * 0.55);
        final ox = math.cos(a) * dist;
        final oy = math.sin(a) * dist - p * r * 0.2;
        canvas.drawCircle(
          Offset(ox, oy),
          r * 0.07 * (1.0 - p * 0.5),
          Paint()..color = colors[i % colors.length].withOpacity((1.0 - p).clamp(0.0, 1.0)),
        );
      }
    }
  }

  void _drawFrontProps(Canvas canvas, double r, SaatyMood mood, double t) {
    if (mood == SaatyMood.sleeping) {
      // Floating Zzz letters drifting up-right
      for (int i = 0; i < 3; i++) {
        final p = (t * 0.45 + i * 0.33) % 1.0;
        final zx = r * (0.62 + p * 0.42);
        final zy = -r * (0.55 + p * 0.85);
        final zSize = r * (0.14 + i * 0.04) * (1.0 - p * 0.3);
        final zPaint = Paint()
          ..color = _sweatBlue.withOpacity((1.0 - p).clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.055
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        final zp = Path()
          ..moveTo(zx - zSize * 0.5, zy - zSize * 0.5)
          ..lineTo(zx + zSize * 0.5, zy - zSize * 0.5)
          ..lineTo(zx - zSize * 0.5, zy + zSize * 0.5)
          ..lineTo(zx + zSize * 0.5, zy + zSize * 0.5);
        canvas.drawPath(zp, zPaint);
      }
    } else if (mood == SaatyMood.thinking) {
      // Glowing floating lightbulb / idea spark top-right
      final bob = math.sin(t * 4.0) * r * 0.06;
      final bx = r * 0.92;
      final by = -r * 0.98 + bob;
      canvas.drawCircle(
        Offset(bx, by),
        r * 0.28,
        Paint()..color = _goldBright.withOpacity(0.24),
      );
      canvas.drawCircle(
        Offset(bx, by),
        r * 0.16,
        Paint()..color = _goldBright,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(bx, by + r * 0.17), width: r * 0.14, height: r * 0.09),
          Radius.circular(r * 0.03),
        ),
        Paint()..color = _inkSlate,
      );
    } else if (mood == SaatyMood.listening) {
      // Pulsing teal audio wave arcs on the left side
      for (int i = 0; i < 3; i++) {
        final p = (t * 1.4 + i * 0.33) % 1.0;
        final wavePaint = Paint()
          ..color = _cyanVisor.withOpacity((1.0 - p).clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.06
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(
          Rect.fromCircle(center: Offset(-r * 0.95, -r * 0.05), radius: r * (0.24 + p * 0.42)),
          math.pi * 0.68,
          math.pi * 0.64,
          false,
          wavePaint,
        );
      }
    } else if (mood == SaatyMood.stretching) {
      // Relaxing rising warm tea/coffee steam wisps
      for (int i = 0; i < 2; i++) {
        final p = (t * 0.6 + i * 0.5) % 1.0;
        final sx = r * (0.85 + i * 0.18);
        final sy = r * 0.35 - p * r * 0.75;
        final steamPaint = Paint()
          ..color = _tealHighlight.withOpacity((1.0 - p).clamp(0.0, 0.85))
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.05
          ..strokeCap = StrokeCap.round;
        final sp = Path()
          ..moveTo(sx, sy + r * 0.18)
          ..quadraticBezierTo(sx + r * 0.08, sy + r * 0.09, sx, sy)
          ..quadraticBezierTo(sx - r * 0.08, sy - r * 0.09, sx, sy - r * 0.18);
        canvas.drawPath(sp, steamPaint);
      }
    } else if (mood == SaatyMood.detective) {
      // Sweeping magnifying glass scanning left-to-right!
      final scanX = math.sin(t * 2.6) * r * 0.35 + r * 0.48;
      final scanY = r * 0.25 + math.cos(t * 2.6) * r * 0.08;
      // Handle
      canvas.drawLine(
        Offset(scanX + r * 0.20, scanY + r * 0.20),
        Offset(scanX + r * 0.46, scanY + r * 0.46),
        Paint()
          ..color = _goldDeep
          ..strokeWidth = r * 0.12
          ..strokeCap = StrokeCap.round,
      );
      // Lens tint + rim
      canvas.drawCircle(
        Offset(scanX, scanY),
        r * 0.28,
        Paint()..color = _cyanVisor.withOpacity(0.28),
      );
      canvas.drawCircle(
        Offset(scanX, scanY),
        r * 0.28,
        Paint()
          ..color = _goldBright
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.08,
      );
      // Lens glint
      canvas.drawCircle(
        Offset(scanX - r * 0.09, scanY - r * 0.09),
        r * 0.055,
        Paint()..color = Colors.white.withOpacity(0.85),
      );
    }
  }

  void _drawMiniStar(Canvas canvas, Offset c, double rad, Color color) {
    final p = Path();
    for (int i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final d = i.isEven ? rad : rad * 0.38;
      final pt = Offset(c.dx + math.cos(a) * d, c.dy + math.sin(a) * d);
      if (i == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    p.close();
    canvas.drawPath(p, Paint()..color = color);
  }

  void _drawShoes(Canvas canvas, double r, SaatyMood mood, double t) {
    final kickL = switch (mood) {
      SaatyMood.celebrating => math.sin(t * 13.0) * 0.25,
      SaatyMood.party => math.sin(t * 17.0) * 0.34,
      SaatyMood.panicked => math.sin(t * 20.0) * 0.18,
      _ => 0.0,
    };
    final kickR = -kickL;

    void drawOneShoe(double x, double angle) {
      canvas.save();
      canvas.translate(x, r * 1.04);
      canvas.rotate(angle);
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
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x > 0 ? r * 0.05 : -r * 0.05, r * 0.04),
            width: r * 0.36,
            height: r * 0.20,
          ),
          Radius.circular(r * 0.10),
        ),
        Paint()..color = _goldDeep,
      );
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
      final domePath = Path()
        ..arcTo(
          Rect.fromCenter(
            center: Offset(0, -r * 0.02),
            width: r * 0.62,
            height: r * 0.52,
          ),
          math.pi,
          math.pi,
          false,
        )
        ..close();
      canvas.drawPath(domePath, Paint()..color = _goldDeep);
      final hiPath = Path()
        ..arcTo(
          Rect.fromCenter(
            center: Offset(-side * r * 0.03, -r * 0.04),
            width: r * 0.56,
            height: r * 0.44,
          ),
          math.pi,
          math.pi,
          false,
        )
        ..close();
      canvas.drawPath(hiPath, Paint()..color = _goldBright);
      canvas.drawCircle(
        Offset(-side * r * 0.12, -r * 0.14),
        r * 0.055,
        Paint()..color = _goldLight,
      );

      if (shake > 0.1) {
        final arcPaint = Paint()
          ..color = _goldBright.withOpacity((shake * 0.9).clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.065
          ..strokeCap = StrokeCap.round;
        for (int i = 1; i <= 2; i++) {
          canvas.drawArc(
            Rect.fromCircle(
              center: Offset(0, -r * 0.08),
              radius: r * (0.38 + i * 0.14),
            ),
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

    void drawArm(Offset start, Offset ctrl, Offset end) {
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, end.dx, end.dy);
      canvas.drawPath(path, armPaint);
      canvas.drawCircle(end, r * 0.115, handPaint);
    }

    switch (mood) {
      case SaatyMood.celebrating:
      case SaatyMood.party:
        final cheerWave = math.sin(t * (mood == SaatyMood.party ? 15.0 : 11.0)) * r * 0.10;
        drawArm(Offset(-r * 0.90, -r * 0.05), Offset(-r * 1.24, -r * 0.34), Offset(-r * 1.15, -r * 0.74 + cheerWave));
        drawArm(Offset(r * 0.90, -r * 0.05), Offset(r * 1.24, -r * 0.34), Offset(r * 1.15, -r * 0.74 - cheerWave));
        break;
      case SaatyMood.stretching:
        final stretch = math.sin(t * 2.4).abs() * r * 0.18;
        drawArm(Offset(-r * 0.88, -r * 0.10), Offset(-r * 1.12, -r * 0.65), Offset(-r * 0.62, -r * 1.05 - stretch));
        drawArm(Offset(r * 0.88, -r * 0.10), Offset(r * 1.12, -r * 0.65), Offset(r * 0.62, -r * 1.05 - stretch));
        break;
      case SaatyMood.panicked:
        final flail = math.sin(t * 22.0) * r * 0.10;
        drawArm(Offset(-r * 0.90, 0), Offset(-r * 1.22, -r * 0.18), Offset(-r * 1.06, -r * 0.55 + flail));
        drawArm(Offset(r * 0.90, 0), Offset(r * 1.22, -r * 0.18), Offset(r * 1.06, -r * 0.55 - flail));
        break;
      case SaatyMood.thinking:
        // Left arm relaxed, right hand touching chin!
        drawArm(Offset(-r * 0.90, r * 0.10), Offset(-r * 1.15, r * 0.32), Offset(-r * 0.88, r * 0.52));
        drawArm(Offset(r * 0.90, r * 0.08), Offset(r * 1.18, r * 0.42), Offset(r * 0.46, r * 0.52));
        break;
      case SaatyMood.proud:
        // Both hands proudly on hips!
        drawArm(Offset(-r * 0.90, 0), Offset(-r * 1.32, r * 0.24), Offset(-r * 0.86, r * 0.50));
        drawArm(Offset(r * 0.90, 0), Offset(r * 1.32, r * 0.24), Offset(r * 0.86, r * 0.50));
        break;
      case SaatyMood.strictGuard:
        // Firm crossed bouncer arms
        drawArm(Offset(-r * 0.92, r * 0.06), Offset(-r * 1.20, r * 0.34), Offset(-r * 0.52, r * 0.48));
        drawArm(Offset(r * 0.92, r * 0.06), Offset(r * 1.20, r * 0.34), Offset(r * 0.52, r * 0.48));
        break;
      case SaatyMood.listening:
        // Left hand cupped attentively near ear, right relaxed
        drawArm(Offset(-r * 0.90, -r * 0.04), Offset(-r * 1.22, -r * 0.22), Offset(-r * 0.96, -r * 0.38));
        drawArm(Offset(r * 0.90, r * 0.10), Offset(r * 1.16, r * 0.30), Offset(r * 0.92, r * 0.50));
        break;
      case SaatyMood.sleeping:
      case SaatyMood.bored:
        drawArm(Offset(-r * 0.90, r * 0.14), Offset(-r * 1.14, r * 0.38), Offset(-r * 0.86, r * 0.58));
        drawArm(Offset(r * 0.90, r * 0.14), Offset(r * 1.14, r * 0.38), Offset(r * 0.86, r * 0.58));
        break;
      case SaatyMood.detective:
        drawArm(Offset(-r * 0.90, r * 0.08), Offset(-r * 1.18, r * 0.28), Offset(-r * 0.88, r * 0.48));
        drawArm(Offset(r * 0.90, r * 0.04), Offset(r * 1.18, r * 0.22), Offset(r * 0.84, r * 0.42));
        break;
      case SaatyMood.focused:
        drawArm(Offset(-r * 0.90, r * 0.08), Offset(-r * 1.18, r * 0.20), Offset(-r * 1.04, r * 0.42));
        drawArm(Offset(r * 0.90, r * 0.08), Offset(r * 1.18, r * 0.20), Offset(r * 1.04, r * 0.42));
        break;
      case SaatyMood.relaxed:
      case SaatyMood.confident:
        final wave = math.sin(t * 4.5) * r * 0.07;
        drawArm(Offset(-r * 0.90, r * 0.06), Offset(-r * 1.22, r * 0.28), Offset(-r * 0.94, r * 0.48));
        drawArm(Offset(r * 0.90, 0), Offset(r * 1.22, -r * 0.10), Offset(r * 1.18, -r * 0.42 + wave));
        break;
    }
  }

  void _drawClockHands(Canvas canvas, double faceR, double t, double speed) {
    final minAngle = (t * 0.65 * speed) - math.pi / 2;
    final hrAngle = (t * 0.12 * speed) - math.pi / 4;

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
    final eyeH = mood == SaatyMood.panicked ? faceR * 0.34 : faceR * 0.30;

    void drawEye(double side) {
      final ex = side * eyeOffsetX;
      if (mood == SaatyMood.sleeping) {
        // Peaceful closed downward U-eyes
        final arcPaint = Paint()
          ..color = _inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = faceR * 0.09
          ..strokeCap = StrokeCap.round;
        final path = Path()
          ..moveTo(ex - eyeW * 0.50, eyeY - eyeH * 0.04)
          ..quadraticBezierTo(ex, eyeY + eyeH * 0.34, ex + eyeW * 0.50, eyeY - eyeH * 0.04);
        canvas.drawPath(path, arcPaint);
        return;
      }
      if (mood == SaatyMood.celebrating ||
          mood == SaatyMood.party ||
          mood == SaatyMood.relaxed ||
          mood == SaatyMood.stretching ||
          mood == SaatyMood.proud) {
        // Joyful upward curved eyes
        final arcPaint = Paint()
          ..color = _inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = faceR * 0.095
          ..strokeCap = StrokeCap.round;
        final path = Path()
          ..moveTo(ex - eyeW * 0.55, eyeY + eyeH * 0.14)
          ..quadraticBezierTo(ex, eyeY - eyeH * 0.44, ex + eyeW * 0.55, eyeY + eyeH * 0.14);
        canvas.drawPath(path, arcPaint);
        return;
      }

      final openFactor = (1.0 - blink).clamp(0.06, 1.0);
      final curH = eyeH * openFactor;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(ex, eyeY), width: eyeW, height: curH),
        Paint()..color = _inkDark,
      );

      if (openFactor > 0.35) {
        final px = ex + pupilX * eyeW * 0.18;
        final py = eyeY + pupilY * curH * 0.18;
        final dotR = mood == SaatyMood.panicked ? eyeW * 0.18 : eyeW * 0.24;
        canvas.drawCircle(
          Offset(px - eyeW * 0.10, py - curH * 0.12),
          dotR,
          Paint()..color = Colors.white,
        );
      }

      if (mood == SaatyMood.bored) {
        canvas.drawRect(
          Rect.fromLTWH(ex - eyeW * 0.6, eyeY - eyeH * 0.58, eyeW * 1.2, eyeH * 0.48),
          Paint()..color = _faceWhite,
        );
      }
    }

    drawEye(-1);
    drawEye(1);

    final browPaint = Paint()
      ..color = _tealDeep
      ..strokeWidth = faceR * 0.09
      ..strokeCap = StrokeCap.round;

    switch (mood) {
      case SaatyMood.focused:
      case SaatyMood.strictGuard:
        canvas.drawLine(
          Offset(-eyeOffsetX - eyeW * 0.45, eyeY - eyeH * 0.72),
          Offset(-eyeOffsetX + eyeW * 0.48, eyeY - eyeH * 0.48),
          browPaint,
        );
        canvas.drawLine(
          Offset(eyeOffsetX + eyeW * 0.45, eyeY - eyeH * 0.72),
          Offset(eyeOffsetX - eyeW * 0.48, eyeY - eyeH * 0.48),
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
      case SaatyMood.thinking:
      case SaatyMood.detective:
      case SaatyMood.confident:
        canvas.drawLine(
          Offset(-eyeOffsetX - eyeW * 0.42, eyeY - eyeH * 0.70),
          Offset(-eyeOffsetX + eyeW * 0.42, eyeY - eyeH * 0.70),
          browPaint,
        );
        canvas.drawLine(
          Offset(eyeOffsetX - eyeW * 0.42, eyeY - eyeH * 0.86),
          Offset(eyeOffsetX + eyeW * 0.44, eyeY - eyeH * 0.76),
          browPaint,
        );
        break;
      case SaatyMood.listening:
        canvas.drawLine(
          Offset(-eyeOffsetX - eyeW * 0.42, eyeY - eyeH * 0.80),
          Offset(-eyeOffsetX + eyeW * 0.42, eyeY - eyeH * 0.80),
          browPaint,
        );
        canvas.drawLine(
          Offset(eyeOffsetX - eyeW * 0.42, eyeY - eyeH * 0.80),
          Offset(eyeOffsetX + eyeW * 0.42, eyeY - eyeH * 0.80),
          browPaint,
        );
        break;
      default:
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
      case SaatyMood.party:
      case SaatyMood.proud:
        final smilePath = Path()
          ..moveTo(-faceR * 0.26, my - faceR * 0.05)
          ..lineTo(faceR * 0.26, my - faceR * 0.05)
          ..quadraticBezierTo(faceR * 0.24, my + faceR * 0.28, 0, my + faceR * 0.28)
          ..quadraticBezierTo(-faceR * 0.24, my + faceR * 0.28, -faceR * 0.26, my - faceR * 0.05);
        canvas.drawPath(smilePath, Paint()..color = _inkDark);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(0, my + faceR * 0.19), width: faceR * 0.24, height: faceR * 0.12),
          Paint()..color = _coralHand,
        );
        break;
      case SaatyMood.sleeping:
        // Soft breathing O-snore mouth
        final breathe = 1.0 + math.sin(t * 1.8) * 0.25;
        canvas.drawOval(
          Rect.fromCenter(center: Offset(0, my + faceR * 0.05), width: faceR * 0.12 * breathe, height: faceR * 0.14 * breathe),
          Paint()..color = _inkDark,
        );
        break;
      case SaatyMood.panicked:
        final jitter = math.sin(t * 24.0) * faceR * 0.02;
        canvas.drawOval(
          Rect.fromCenter(center: Offset(0, my + faceR * 0.04 + jitter), width: faceR * 0.22, height: faceR * 0.28),
          Paint()..color = _inkDark,
        );
        break;
      case SaatyMood.thinking:
        // Sideways thoughtful hmm curve
        final p = Path()
          ..moveTo(-faceR * 0.14, my + faceR * 0.06)
          ..quadraticBezierTo(faceR * 0.04, my, faceR * 0.18, my + faceR * 0.06);
        canvas.drawPath(p, strokePaint);
        break;
      case SaatyMood.bored:
      case SaatyMood.strictGuard:
        canvas.drawLine(
          Offset(-faceR * 0.18, my + faceR * 0.04),
          Offset(faceR * 0.18, my + faceR * 0.02),
          strokePaint,
        );
        break;
      case SaatyMood.focused:
      case SaatyMood.detective:
        final p = Path()
          ..moveTo(-faceR * 0.14, my + faceR * 0.04)
          ..quadraticBezierTo(0, my + faceR * 0.08, faceR * 0.16, my - faceR * 0.02);
        canvas.drawPath(p, strokePaint);
        break;
      case SaatyMood.listening:
      case SaatyMood.stretching:
      case SaatyMood.relaxed:
      case SaatyMood.confident:
        final p = Path()
          ..moveTo(-faceR * 0.22, my - faceR * 0.02)
          ..quadraticBezierTo(0, my + faceR * 0.22, faceR * 0.24, my - faceR * 0.06);
        canvas.drawPath(p, strokePaint);
        break;
    }
  }

  void _drawFocusVisor(Canvas canvas, double faceR, double drop, bool isStrict) {
    final ease = Curves.easeOutBack.transform(drop.clamp(0.0, 1.0));
    final vy = -faceR * 0.85 + ease * faceR * 0.77;
    final visorRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(0, vy), width: faceR * 1.48, height: faceR * 0.44),
      Radius.circular(faceR * 0.20),
    );
    final fill = isStrict ? const Color(0xFFB45309) : const Color(0xFF0891B2);
    final border = isStrict ? _goldBright : _cyanVisor;
    canvas.drawRRect(
      visorRect,
      Paint()..color = fill.withOpacity(0.76 * drop.clamp(0.0, 1.0)),
    );
    canvas.drawRRect(
      visorRect,
      Paint()
        ..color = border.withOpacity(0.95 * drop.clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = faceR * 0.06,
    );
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
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(0, h * 0.44), width: w * 0.94, height: h * 0.22),
        Radius.circular(h * 0.10),
      ),
      Paint()..color = _goldDeep,
    );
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
