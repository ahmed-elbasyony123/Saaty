import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  static final Map<LogicalKeyboardKey, String> _topRowDigits = {
    LogicalKeyboardKey.digit0: '0',
    LogicalKeyboardKey.digit1: '1',
    LogicalKeyboardKey.digit2: '2',
    LogicalKeyboardKey.digit3: '3',
    LogicalKeyboardKey.digit4: '4',
    LogicalKeyboardKey.digit5: '5',
    LogicalKeyboardKey.digit6: '6',
    LogicalKeyboardKey.digit7: '7',
    LogicalKeyboardKey.digit8: '8',
    LogicalKeyboardKey.digit9: '9',
  };

  static final Map<LogicalKeyboardKey, String> _numpadDigits = {
    LogicalKeyboardKey.numpad0: '0',
    LogicalKeyboardKey.numpad1: '1',
    LogicalKeyboardKey.numpad2: '2',
    LogicalKeyboardKey.numpad3: '3',
    LogicalKeyboardKey.numpad4: '4',
    LogicalKeyboardKey.numpad5: '5',
    LogicalKeyboardKey.numpad6: '6',
    LogicalKeyboardKey.numpad7: '7',
    LogicalKeyboardKey.numpad8: '8',
    LogicalKeyboardKey.numpad9: '9',
  };

  /// The digit a physical key stands for, from the top row or the Numpad.
  static String? digitFor(LogicalKeyboardKey key) =>
      _topRowDigits[key] ?? _numpadDigits[key];

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen>
    with SingleTickerProviderStateMixin {
  /// Desktop keys are 68 px with a 10 px gap (#32): three keys and two gaps are
  /// 224 px inside the 340 px card, so nothing clips at the 860x620 minimum
  /// window, and the whole card fits without scrolling.
  static const double desktopKeySize = 68;
  static const double mobileKeySize = 72;
  static const double rowGap = 10;

  final FocusNode _keyboardFocus = FocusNode(debugLabel: 'lock-pin');

  String _entered = '';
  String? _error;
  Timer? _clearTimer;
  late AnimationController _shakeCtrl;

  bool get _supportsBiometrics =>
      AppDependencies.current.capabilities.supportsBiometrics;

  bool get _isDesktop => AppDependencies.current.capabilities.isDesktop;

  double get _keySize => _isDesktop ? desktopKeySize : mobileKeySize;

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
    _clearTimer?.cancel();
    _keyboardFocus.dispose();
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

  static String? digitFor(LogicalKeyboardKey key) => LockScreen.digitFor(key);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // A held key must not type four digits and submit a wrong PIN.
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final digit = digitFor(event.logicalKey);
    if (digit != null) {
      _onDigit(digit);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _onBackspace();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _clear();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _clear() {
    _clearTimer?.cancel();
    if (_entered.isEmpty && _error == null) return;
    HapticService.tap();
    setState(() {
      _entered = '';
      _error = null;
    });
  }

  void _onDigit(String d) {
    _clearTimer?.cancel();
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
        _clearTimer = Timer(const Duration(milliseconds: 420), () {
          if (mounted) setState(() => _entered = '');
        });
      }
    }
  }

  void _onBackspace() {
    _clearTimer?.cancel();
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
          width: _keySize,
          height: _keySize,
          child: Center(
            child: icon != null
                ? Icon(icon, size: _isDesktop ? 24 : 26, color: cs.onSurface)
                : Text(
                    label,
                    style: TextStyle(
                      fontSize: _isDesktop ? 22 : 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// The Clear key. Desktop has no biometrics, so the slot the fingerprint key
  /// would take says مسح instead of leaving a hole (#32).
  Widget _clearKey() {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _clear,
        child: SizedBox(
          width: _keySize,
          height: _keySize,
          child: Center(
            child: Text(
              'مسح',
              style: TextStyle(
                fontSize: _isDesktop ? 15 : 16,
                fontWeight: FontWeight.w800,
                color: cs.onSurfaceVariant,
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
        child: Focus(
          focusNode: _keyboardFocus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: SingleChildScrollView(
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
                        const SizedBox(height: rowGap),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: ['4', '5', '6']
                              .map((d) => _buildKey(d, onTap: () => _onDigit(d)))
                              .toList(),
                        ),
                        const SizedBox(height: rowGap),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: ['7', '8', '9']
                              .map((d) => _buildKey(d, onTap: () => _onDigit(d)))
                              .toList(),
                        ),
                        const SizedBox(height: rowGap),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            if (_supportsBiometrics)
                              _buildKey(
                                '',
                                icon: Icons.fingerprint_rounded,
                                onTap: _tryBiometric,
                              )
                            else
                              _clearKey(),
                            _buildKey('0', onTap: () => _onDigit('0')),
                            _buildKey('', icon: Icons.backspace_outlined, onTap: _onBackspace),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_isDesktop) ...[
                    const SizedBox(height: 14),
                    Text(
                      'لوحة المفاتيح: الأرقام، Backspace للمسح، Esc لتفريغ الرمز',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}
