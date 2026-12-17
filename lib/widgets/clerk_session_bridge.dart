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

class _ClerkSessionBridgeState extends State<ClerkSessionBridge> {
  String? _lastUserId;
  bool _hasLast = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = ClerkAuth.of(context);
    ClerkAuthService.instance.attach(auth);
    final uid = auth.user?.id;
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
    final auth = ClerkAuthService.instance.authState;
    if (auth != null) ClerkAuthService.instance.detach(auth);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
