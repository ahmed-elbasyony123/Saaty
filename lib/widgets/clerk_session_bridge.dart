import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import '../services/clerk_auth_service.dart';

/// Keeps [ClerkAuthService] in sync with the ClerkAuth widget tree.
/// Must be placed below a [ClerkAuth] widget.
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

class _ClerkSessionBridgeState extends State<ClerkSessionBridge>
    with WidgetsBindingObserver {
  ClerkAuthState? _auth;
  String? _lastUserId;
  bool _hasLast = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = ClerkAuth.of(context);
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

  Future<void> _refreshOnResume() async {
    final auth = _auth;
    if (auth == null) return;
    try {
      await auth.refreshClient();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshOnResume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.removeListener(_handleAuthChanged);
    final auth = ClerkAuthService.instance.authState;
    if (auth != null) ClerkAuthService.instance.detach(auth);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
