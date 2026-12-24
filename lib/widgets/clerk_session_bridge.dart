import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import '../services/clerk_auth_service.dart';

/// Keeps [ClerkAuthService] in sync with the ClerkAuth widget tree when online,
/// and degrades safely to a no-op pass-through when offline.
class ClerkSessionBridge extends StatefulWidget {
  final Widget child;
  final ValueChanged<String?>? onUserIdChanged;

  const ClerkSessionBridge({
    super.key,
    required this.child,
    this.onUserIdChanged,
  });

  @override
  State<ClerkSessionBridge> createState() => _ClerkSessionBridgeState();
}

class _ClerkSessionBridgeState extends State<ClerkSessionBridge> {
  ClerkAuthState? _auth;
  String? _lastUserId;
  bool _hasLast = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAuthFromContext();
  }

  @override
  void didUpdateWidget(covariant ClerkSessionBridge oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Re-check when the MaterialApp subtree is reparented under ClerkAuth
    // after transitioning from offline to online.
    _syncAuthFromContext();
  }

  void _syncAuthFromContext() {
    final auth = ClerkAuthService.maybeOf(context);
    if (auth == null) return;
    if (!identical(auth, _auth)) {
      _auth?.removeListener(_handleAuthChanged);
      _auth = auth;
      auth.addListener(_handleAuthChanged);
    }
    ClerkAuthService.instance.attach(auth);
    _syncUser(auth.user?.id);
  }

  void _handleAuthChanged() {
    final auth = _auth;
    if (auth == null) return;
    ClerkAuthService.instance.attach(auth);
    _syncUser(auth.user?.id);
  }

  void _syncUser(String? uid) {
    if (!_hasLast || uid != _lastUserId) {
      _hasLast = true;
      _lastUserId = uid;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onUserIdChanged?.call(uid);
      });
    }
  }

  @override
  void dispose() {
    _auth?.removeListener(_handleAuthChanged);
    final auth = ClerkAuthService.instance.authState;
    if (auth != null) ClerkAuthService.instance.detach(auth);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
