import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

class SaatyLottie extends StatelessWidget {
  final String assetName;
  final double size;
  final bool repeat;
  final bool animate;
  final String accessoryKey; // '' | 'crown' | 'visor' | 'halo'
  final IconData fallbackIcon;
  final Color fallbackColor;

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
  }) : _legacyAccessory = accessoryEmoji;

  final String _legacyAccessory;

  String _resolveAsset() {
    final acc = accessoryKey.isNotEmpty ? accessoryKey : _legacyAccessory;
    if (assetName == 'mascot_welcome.json' || assetName == 'mascot_focus_zen.json') {
      if (acc == 'crown' || acc == '👑') return 'mascot_crown.json';
      if (acc == 'visor' || acc == '😎') return 'mascot_visor.json';
      if (acc == 'halo' || acc == '🎉') return 'mascot_halo.json';
    }
    return assetName;
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _resolveAsset();
    return SizedBox(
      width: size,
      height: size,
      child: Lottie.asset(
        'assets/lottie/$resolved',
        width: size,
        height: size,
        fit: BoxFit.contain,
        repeat: repeat,
        animate: animate,
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: fallbackColor.withOpacity(0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(fallbackIcon, size: size * 0.5, color: fallbackColor),
        ),
      ),
    );
  }
}
