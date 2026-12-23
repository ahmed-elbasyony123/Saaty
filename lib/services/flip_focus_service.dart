import 'dart:async';
import 'package:sensors_plus/sensors_plus.dart';
import '../platform/platform.dart';

/// Detects when the user places the phone face-down on a flat surface
/// ("Flip to Focus") and when they pick it back up face-up, using a 1.5-second
/// stability window to avoid accidental triggers while walking or pocketing.
class FlipFocusService {
  StreamSubscription<AccelerometerEvent>? _sub;
  Timer? _debounce;
  bool _isFaceDown = false;
  bool? _pendingState;

  bool get isListening => _sub != null;
  bool get isFaceDown => _isFaceDown;

  void start({
    required void Function() onFaceDown,
    required void Function() onFaceUp,
  }) {
    stop();
    if (!AppDependencies.current.capabilities.supportsFlipToFocus) return;
    try {
      _sub = accelerometerEventStream(samplingPeriod: const Duration(milliseconds: 200)).listen(
        (event) {
          final flatEnough = event.x.abs() < 3.2 && event.y.abs() < 3.2;
          final detectedDown = flatEnough && event.z < -8.2;
          final detectedUp = event.z > 6.8;

          if (detectedDown && !_isFaceDown) {
            _scheduleTransition(true, onFaceDown);
          } else if (detectedUp && _isFaceDown) {
            _scheduleTransition(false, onFaceUp);
          } else if (!detectedDown && _pendingState == true) {
            _debounce?.cancel();
            _pendingState = null;
          } else if (!detectedUp && _pendingState == false) {
            _debounce?.cancel();
            _pendingState = null;
          }
        },
        onError: (_) {
          // Ignore sensor errors on emulators/devices without accelerometer.
        },
      );
    } catch (_) {
      // Ignore on unsupported platforms.
    }
  }

  void _scheduleTransition(bool targetDown, void Function() callback) {
    if (_pendingState == targetDown) return;
    _debounce?.cancel();
    _pendingState = targetDown;
    _debounce = Timer(const Duration(milliseconds: 1500), () {
      _pendingState = null;
      if (_isFaceDown == targetDown) return;
      _isFaceDown = targetDown;
      callback();
    });
  }

  void stop() {
    _debounce?.cancel();
    _debounce = null;
    _pendingState = null;
    _isFaceDown = false;
    _sub?.cancel();
    _sub = null;
  }
}
