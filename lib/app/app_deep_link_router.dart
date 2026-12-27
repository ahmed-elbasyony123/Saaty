import 'dart:async';

/// Handler called when a `saaty://room/<code>` link is ready to open.
///
/// Returns `true` if navigation was dispatched, or `false` if the navigator
/// is not yet mounted so the code remains queued for a subsequent retry.
typedef RoomLinkHandler = bool Function(String code);

/// Handler for the focus widget's links (#168). `start` is true for
/// `saaty://focus/start`, which means "open the timer and start a session".
typedef FocusLinkHandler = void Function({required bool start});

/// Pure-Dart router for incoming `saaty://` deep links.
///
/// Guarantees:
/// - `saaty://oauth-callback` URIs arriving before any subscriber listens
///   (e.g., cold start or before `ClerkAuth` mounts) are buffered in FIFO order
///   and replayed as soon as a listener subscribes.
/// - `saaty://room/<code>` (or `saaty://room?code=<code>`) links are queued
///   until local initialization, onboarding, and PIN unlock have all completed.
class AppDeepLinkRouter {
  AppDeepLinkRouter({
    this.onOpenRoom,
    this.onQuitRequested,
    this.onOpenFocus,
  });

  /// Canonical OAuth redirect URI allowlisted in Clerk and OS handlers.
  static const String oauthRedirectUri = 'saaty://oauth-callback';

  final RoomLinkHandler? onOpenRoom;

  /// Runs when an installer or an upgrade asks the running app to leave.
  final void Function()? onQuitRequested;

  /// Runs when the home-screen focus widget's tap reaches the app as a link.
  ///
  /// The widget already delivers taps through `HomeWidgetLaunchIntent`, but the
  /// same URI can also arrive on the `app_links` stream, and it used to be
  /// dropped there: the button opened the app and did nothing.
  final FocusLinkHandler? onOpenFocus;

  final List<Uri> _oauthBuffer = <Uri>[];
  final Set<MultiStreamController<Uri?>> _oauthSubscribers =
      <MultiStreamController<Uri?>>{};
  StreamSubscription<Uri>? _linkSub;

  late final Stream<Uri?> oauthCallbackStream = Stream<Uri?>.multi(
    (controller) {
      if (_disposed) {
        controller.close();
        return;
      }
      _oauthSubscribers.add(controller);
      if (_oauthBuffer.isNotEmpty) {
        final buffered = List<Uri>.of(_oauthBuffer);
        _oauthBuffer.clear();
        for (final uri in buffered) {
          controller.add(uri);
        }
      }
      controller.onCancel = () {
        _oauthSubscribers.remove(controller);
      };
    },
    isBroadcast: true,
  );

  String? _pendingRoomCode;
  bool? _pendingFocusStart;
  bool _canOpenRoom = false;
  bool _disposed = false;

  String? get pendingRoomCode => _pendingRoomCode;

  bool get canOpenRoom => _canOpenRoom;

  /// `saaty://quit` is how a tray-hidden instance is asked to exit cleanly.
  static bool isQuitRequest(Uri? uri) =>
      uri != null && uri.scheme == 'saaty' && uri.host == 'quit';

  static bool isFocusLink(Uri? uri) =>
      uri != null && uri.scheme == 'saaty' && uri.host == 'focus';

  /// True for `saaty://focus/start`, false for a bare `saaty://focus`.
  static bool wantsFocusStart(Uri? uri) {
    if (!isFocusLink(uri)) return false;
    return uri!.pathSegments.isNotEmpty &&
        uri.pathSegments.first.toLowerCase() == 'start';
  }

  /// The queued widget request, when the app was not ready to take it yet.
  bool? get pendingFocusStart => _pendingFocusStart;

  static bool isOAuthCallback(Uri? uri) =>
      uri != null && uri.scheme == 'saaty' && uri.host == 'oauth-callback';

  static final RegExp _roomCodePattern = RegExp(r'^[A-Za-z0-9_-]{4,32}$');

  static String? extractFocusRoomCode(Uri? uri) {
    if (uri == null || uri.scheme != 'saaty' || uri.host != 'room') return null;
    if (uri.pathSegments.isNotEmpty) {
      final seg = uri.pathSegments.first.trim();
      if (seg.isNotEmpty) {
        return _roomCodePattern.hasMatch(seg) ? seg : null;
      }
    }
    final q = uri.queryParameters['code']?.trim() ?? '';
    return _roomCodePattern.hasMatch(q) ? q : null;
  }

  /// Subscribes to cold-start and runtime link sources.
  Future<void> attachLinkSource({
    Future<Uri?> Function()? getInitialLink,
    Stream<Uri>? uriStream,
  }) async {
    if (_disposed) return;
    if (getInitialLink != null) {
      try {
        final initial = await getInitialLink();
        if (!_disposed) handleUri(initial);
      } catch (_) {}
    }
    if (_disposed || uriStream == null) return;
    await _linkSub?.cancel();
    _linkSub = uriStream.listen(
      handleUri,
      onError: (_) {},
    );
  }

  /// Routes an incoming URI. Returns `true` if recognized and accepted.
  bool handleUri(Uri? uri) {
    if (_disposed || uri == null) return false;
    if (isQuitRequest(uri)) {
      onQuitRequested?.call();
      return true;
    }
    if (isOAuthCallback(uri)) {
      _dispatchOAuthCallback(uri);
      return true;
    }
    if (isFocusLink(uri)) {
      _pendingFocusStart = wantsFocusStart(uri);
      _drainPendingFocus();
      return true;
    }
    final roomCode = extractFocusRoomCode(uri);
    if (roomCode != null) {
      _pendingRoomCode = roomCode;
      _drainPendingRoomCode();
      return true;
    }
    return false;
  }

  /// Updates whether queued room deep links may navigate immediately.
  void updateNavigationGate({
    required bool loading,
    required bool onboardingDone,
    required bool isLocked,
  }) {
    if (_disposed) return;
    _canOpenRoom = !loading && onboardingDone && !isLocked;
    _drainPendingRoomCode();
    _drainPendingFocus();
  }

  /// Retries dispatching a queued room deep link (e.g., after first frame).
  void flushPendingRoom() {
    _drainPendingRoomCode();
    _drainPendingFocus();
  }

  void _drainPendingFocus() {
    if (_disposed || !_canOpenRoom) return;
    final start = _pendingFocusStart;
    final handler = onOpenFocus;
    if (start == null || handler == null) return;
    _pendingFocusStart = null;
    handler(start: start);
  }

  void _dispatchOAuthCallback(Uri uri) {
    if (_oauthSubscribers.isEmpty) {
      _oauthBuffer.add(uri);
      return;
    }
    for (final subscriber in List<MultiStreamController<Uri?>>.of(
      _oauthSubscribers,
    )) {
      subscriber.add(uri);
    }
  }

  void _drainPendingRoomCode() {
    if (_disposed || !_canOpenRoom) return;
    final code = _pendingRoomCode;
    final handler = onOpenRoom;
    if (code == null || handler == null) return;
    if (handler(code)) {
      _pendingRoomCode = null;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pendingRoomCode = null;
    _pendingFocusStart = null;
    _oauthBuffer.clear();
    _linkSub?.cancel();
    _linkSub = null;
    final subscribers =
        List<MultiStreamController<Uri?>>.of(_oauthSubscribers);
    _oauthSubscribers.clear();
    for (final subscriber in subscribers) {
      subscriber.close();
    }
  }
}
