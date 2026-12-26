import 'package:flutter/foundation.dart';

/// OS-neutral capability flags driving mobile vs desktop behavior.
///
/// Driven solely by [defaultTargetPlatform] and `!kIsWeb` so there are zero
/// `Platform.is*` checks anywhere outside `lib/platform/`.
class PlatformCapabilities {
  final TargetPlatform targetPlatform;
  final bool isWeb;

  const PlatformCapabilities.forTarget({
    required this.targetPlatform,
    this.isWeb = false,
  });

  factory PlatformCapabilities.current() => PlatformCapabilities.forTarget(
        targetPlatform: defaultTargetPlatform,
        isWeb: kIsWeb,
      );

  const PlatformCapabilities.android()
      : targetPlatform = TargetPlatform.android,
        isWeb = false;

  const PlatformCapabilities.windows()
      : targetPlatform = TargetPlatform.windows,
        isWeb = false;

  const PlatformCapabilities.macOS()
      : targetPlatform = TargetPlatform.macOS,
        isWeb = false;

  const PlatformCapabilities.linux()
      : targetPlatform = TargetPlatform.linux,
        isWeb = false;

  bool get isAndroid => !isWeb && targetPlatform == TargetPlatform.android;
  bool get isIOS => !isWeb && targetPlatform == TargetPlatform.iOS;
  bool get isWindows => !isWeb && targetPlatform == TargetPlatform.windows;
  bool get isMacOS => !isWeb && targetPlatform == TargetPlatform.macOS;
  bool get isLinux => !isWeb && targetPlatform == TargetPlatform.linux;

  bool get isMobile => isAndroid || isIOS;
  bool get isDesktop => isWindows || isMacOS || isLinux;

  // --- Android-only / mobile-only capabilities ---
  bool get supportsOverlayPermission => isAndroid;
  bool get supportsHaptics => isMobile;
  bool get supportsFlipToFocus => isAndroid;
  bool get supportsHardMode => isAndroid;
  bool get supportsForegroundTimerService => isAndroid;
  bool get supportsHomeWidgets => isAndroid;
  bool get supportsScreenPinning => isAndroid;
  bool get supportsVoiceDictation => isMobile;
  bool get supportsBiometrics => isMobile;
  bool get supportsWatchMode => isAndroid;
  bool get supportsBatteryLevel => isAndroid;
  bool get supportsScreenRotation => isMobile;
  bool get supportsKeepAwake => !isWeb && (isAndroid || isDesktop);

  // --- Audio capabilities ---

  /// Whether `AudioPlayer.setAudioContext` maps onto a real audio session.
  ///
  /// Only Android reads the context into `AudioManager`; desktop and iOS
  /// ignore it, so #28 gates every `setAudioContext` call behind this flag.
  bool get supportsAudioContext => isAndroid;

  /// Whether procedural UI SFX are written once to
  /// `<appSupport>/sfx_cache/<key>.wav` and played through `DeviceFileSource`.
  ///
  /// Windows Media Foundation plays a file source reliably while in-memory
  /// `BytesSource` stutters or fails (#28); Android and iOS keep
  /// `BytesSource`, which needs no filesystem write on the audio path.
  bool get usesFileBasedSfx => isWindows;

  // --- Desktop capabilities ---
  bool get supportsSystemTray => isDesktop;
  bool get supportsMiniMode => isDesktop;
  bool get supportsStartupToggle => isDesktop;
  bool get supportsNativeFileDialogs => isDesktop;
  bool get supportsDesktopWindowControls => isDesktop;

  /// Returns whether the small-viewport Wear OS watch UI should auto-activate.
  /// Always `false` on desktop so compact Mini Mode windows never render WatchScreen.
  bool shouldAutoActivateWatchMode({
    required double maxWidth,
    required double maxHeight,
  }) =>
      supportsWatchMode && maxWidth < 300 && maxHeight < 340;

  /// Sanitizes a session's `hardMode` flag without altering stored preferences.
  /// Desktop always records `hardMode: false`.
  bool effectiveHardMode(bool requested) => supportsHardMode && requested;
}
