import 'package:flutter/material.dart';
import '../platform/platform.dart';
import '../services/haptic_service.dart';
import '../services/security_service.dart';
import '../widgets/saaty_lottie.dart';

class LockScreen extends StatefulWidget {
  final String expectedPinHash;
  final VoidCallback onUnlocked;

  const LockScreen({
    super.key,
    required this.expectedPinHash,
    required this.onUnlocked,
  });

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen>
    with SingleTickerProviderStateMixin {
  String _entered = '';
  String? _error;
  late AnimationController _shakeCtrl;

  bool get _supportsBiometrics =>
      AppDependencies.current.capabilities.supportsBiometrics;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    if (_supportsBiometrics) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
    }
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    super.dispose();
  }

  Future<void> _tryBiometric() async {
    final ok = await SecurityService.authenticateWithBiometrics();
    if (ok && mounted) {
      HapticService.success();
      widget.onUnlocked();
    }
  }

  void _onDigit(String d) {
    if (_entered.length >= 4) return;
    HapticService.medium();
    setState(() {
      _error = null;
      _entered += d;
    });
    if (_entered.length == 4) {
      if (SecurityService.verifyPin(_entered, widget.expectedPinHash)) {
        HapticService.success();
        widget.onUnlocked();
      } else {
        HapticService.error();
        _shakeCtrl.forward(from: 0);
        setState(() {
          _error = 'رمز PIN غير صحيح — حاول مرة أخرى';
        });
        Future.delayed(const Duration(milliseconds: 420), () {
          if (mounted) setState(() => _entered = '');
        });
      }
    }
  }

  void _onBackspace() {
    if (_entered.isEmpty) return;
    HapticService.tap();
    setState(() {
      _entered = _entered.substring(0, _entered.length - 1);
      _error = null;
    });
  }

  Widget _buildKey(String label, {VoidCallback? onTap, IconData? icon}) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHighest.withOpacity(0.55),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 72,
          height: 72,
          child: Center(
            child: icon != null
                ? Icon(icon, size: 26, color: cs.onSurface)
                : Text(
                    label,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SaatyLottie(assetName: 'mascot_visor.json', size: 96),
                  const SizedBox(height: 12),
                  const Text(
                    'ساعتي محمي برمز PIN',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _error ??
                        (_supportsBiometrics
                            ? 'أدخل رمز PIN المكوّن من 4 أرقام أو استخدم البصمة'
                            : 'أدخل رمز PIN المكوّن من 4 أرقام'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: _error != null ? cs.error : cs.onSurfaceVariant,
                      fontWeight: _error != null ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 22),

                  // 4 Animated PIN Dots with Shake
                  AnimatedBuilder(
                    animation: _shakeCtrl,
                    builder: (_, child) {
                      final dx = _shakeCtrl.isAnimating
                          ? ((_shakeCtrl.value * 4).floor().isEven ? 10.0 : -10.0)
                          : 0.0;
                      return Transform.translate(offset: Offset(dx, 0), child: child);
                    },
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(4, (i) {
                          final filled = i < _entered.length;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            width: filled ? 18 : 15,
                            height: filled ? 18 : 15,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: filled ? cs.primary : Colors.transparent,
                              border: Border.all(
                                color: _error != null ? cs.error : cs.primary,
                                width: 2.2,
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),

                  // Built-in 3x4 Numeric Keypad (LTR order: 1-2-3, 4-5-6, 7-8-9, Bio-0-Del)
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: ['1', '2', '3']
                              .map((d) => _buildKey(d, onTap: () => _onDigit(d)))
                              .toList(),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: ['4', '5', '6']
                              .map((d) => _buildKey(d, onTap: () => _onDigit(d)))
                              .toList(),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: ['7', '8', '9']
                              .map((d) => _buildKey(d, onTap: () => _onDigit(d)))
                              .toList(),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            if (_supportsBiometrics)
                              _buildKey('', icon: Icons.fingerprint_rounded, onTap: _tryBiometric)
                            else
                              const SizedBox(width: 72, height: 72),
                            _buildKey('0', onTap: () => _onDigit('0')),
                            _buildKey('', icon: Icons.backspace_outlined, onTap: _onBackspace),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
