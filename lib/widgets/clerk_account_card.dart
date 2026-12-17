import 'dart:async';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';

/// Login card shown in Settings/Onboarding when sign-in is configured.
class ClerkAccountCard extends StatelessWidget {
  const ClerkAccountCard({super.key});

  Future<void> _openLogin(BuildContext context) async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ClerkLoginScreen()),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF58CC02),
          content: Text('تم تسجيل الدخول بنجاح ✅'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final auth = ClerkAuth.of(context);
    final user = auth.user;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'تسجيل الدخول',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              user != null
                  ? 'أنت مسجّل الدخول.'
                  : 'سجّل الدخول أو أنشئ حساباً لمزامنة يومياتك باسم حسابك.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: user != null
                  ? OutlinedButton.icon(
                      onPressed: () async {
                        await auth.signOut();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم تسجيل الخروج')),
                          );
                        }
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('تسجيل الخروج'),
                    )
                  : FilledButton.icon(
                      onPressed: () => _openLogin(context),
                      icon: const Icon(Icons.login),
                      label: const Text('تسجيل الدخول / إنشاء حساب'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sign-in page. Confirms the session as soon as the app returns from the
/// browser OAuth flow, then closes automatically when the user is signed in.
class ClerkLoginScreen extends StatefulWidget {
  const ClerkLoginScreen({super.key});

  @override
  State<ClerkLoginScreen> createState() => _ClerkLoginScreenState();
}

class _ClerkLoginScreenState extends State<ClerkLoginScreen>
    with WidgetsBindingObserver {
  ClerkAuthState? _auth;
  bool _confirming = false;
  bool _finished = false;
  int _retryTicks = 0;
  Timer? _retryTimer;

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
    _handleAuthChanged();
  }

  void _handleAuthChanged() {
    if (!mounted || _finished) return;
    if (_auth?.user != null) _completeLogin();
  }

  void _completeLogin() {
    if (_finished || !mounted) return;
    _finished = true;
    _retryTimer?.cancel();
    Navigator.of(context).pop(true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _confirmLogin();
    }
  }

  Future<void> _confirmLogin() async {
    final auth = _auth;
    if (auth == null || _finished || _confirming) return;
    if (auth.user != null) {
      _completeLogin();
      return;
    }
    setState(() => _confirming = true);
    _retryTicks = 0;
    await _tryRefresh();
  }

  Future<void> _tryRefresh() async {
    final auth = _auth;
    if (auth == null || _finished || !mounted) return;
    try {
      await auth.refreshClient();
    } catch (_) {}
    if (!mounted || _finished) return;
    if (auth.user != null) {
      _completeLogin();
      return;
    }
    if (_retryTicks++ < 6) {
      _retryTimer = Timer(const Duration(seconds: 1), _tryRefresh);
    } else if (mounted) {
      setState(() => _confirming = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.removeListener(_handleAuthChanged);
    _retryTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تسجيل الدخول')),
      body: SafeArea(
        child: Stack(
          children: [
            ClerkErrorListener(child: ClerkAuthentication()),
            if (_confirming)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withOpacity(0.35),
                  child: Center(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 20,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            CircularProgressIndicator(),
                            SizedBox(height: 12),
                            Text(
                              'جاري تأكيد تسجيل الدخول...',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
