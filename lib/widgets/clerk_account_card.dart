import 'dart:async';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import '../app/external_browser_flow.dart';
import '../services/clerk_auth_service.dart';
import '../services/sign_out_policy.dart';

/// Login card shown in Settings/Onboarding when sign-in is configured.
class ClerkAccountCard extends StatelessWidget {
  final VoidCallback? onSignedIn;

  /// What a sign-out would discard, asked before the session ends: signing out
  /// now also isolates the device from the account that leaves (#35).
  final Future<SignOutPlan> Function()? signOutPlan;

  const ClerkAccountCard({super.key, this.onSignedIn, this.signOutPlan});

  /// Warns about unsynced work before a sign-out, and lets the user back out.
  Future<bool> _confirmSignOut(BuildContext context) async {
    final plan = signOutPlan == null ? null : await signOutPlan!();
    if (!context.mounted) return false;
    if (plan == null || !plan.needsWarning) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: Text(
          '${plan.warningMessage}\n\n'
          'بعد تسجيل الخروج هتتمسح بيانات الحساب من الجهاز، '
          'والحساب التاني مش هيشوف حاجة منها.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('تسجيل الخروج ومسح الجهاز'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _openLogin(BuildContext context) async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ClerkLoginScreen()),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF0F766E),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(top: 24, bottom: 24, left: 16, right: 16),
          duration: const Duration(seconds: 2),
          content: const Text(
            'تم تسجيل الدخول بنجاح ✅',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      );
      onSignedIn?.call();
    }
  }

  static String _userLabel(dynamic user) {
    try {
      final email = user.email;
      if (email is String && email.trim().isNotEmpty) return email.trim();
    } catch (_) {}
    try {
      final primary = user.primaryEmailAddress;
      if (primary is String && primary.trim().isNotEmpty) return primary.trim();
      if (primary != null) {
        final addr = (primary as dynamic).emailAddress;
        if (addr is String && addr.trim().isNotEmpty) return addr.trim();
      }
    } catch (_) {}
    try {
      final name = user.name;
      if (name is String && name.trim().isNotEmpty) return name.trim();
    } catch (_) {}
    try {
      final first = user.firstName;
      if (first is String && first.trim().isNotEmpty) return first.trim();
    } catch (_) {}
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final auth = ClerkAuthService.maybeOf(context);
    if (auth == null) {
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
                'التطبيق يعمل حالياً بدون إنترنت. اتصل بالإنترنت لتسجيل الدخول ومزامنة يومياتك.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    ClerkAuthService.instance.onRetryConnection?.call();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('جاري التحقق من الاتصال بالإنترنت...'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  icon: const Icon(Icons.wifi_find_rounded),
                  label: const Text('إعادة المحاولة عند توفر الإنترنت'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final user = auth.user;
        final label = user == null ? '' : _userLabel(user);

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
                      ? 'أنت مسجّل الدخول.${label.isNotEmpty ? '\n$label' : ''}'
                      : 'سجّل الدخول أو أنشئ حساباً لمزامنة يومياتك باسم حسابك.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: user != null
                      ? OutlinedButton.icon(
                          onPressed: () async {
                            if (!await _confirmSignOut(context)) return;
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
      },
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
  final ExternalBrowserFlow _flow = ExternalBrowserFlow();
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The dialog only exists while a sign-in is in flight, so that is the
    // window in which a refocus may refresh the session.
    _flow.begin();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = ClerkAuthService.maybeOf(context);
    if (auth == null) return;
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
    if (state != AppLifecycleState.resumed) return;
    // Only a refocus that follows a browser hand-off may touch the session: an
    // unconditional refresh on resume races the rotating token into a silent
    // sign-out.
    if (!_flow.shouldRefreshOnResume) return;
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted && !_finished) _confirmLogin();
    });
  }

  Future<void> _confirmLogin() async {
    final auth = _auth;
    if (auth == null || _finished || _confirming) return;
    if (auth.user != null) {
      _flow.succeed();
      _completeLogin();
      return;
    }
    setState(() => _confirming = true);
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
      _flow.succeed();
      _completeLogin();
      return;
    }
    if (_flow.registerAttempt()) {
      _retryTimer = Timer(const Duration(seconds: 1), _tryRefresh);
    } else if (mounted) {
      // Out of attempts: stop spinning and hand control back to the user.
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
            if (_flow.isCancelled)
              Positioned(
                left: 16,
                right: 16,
                top: 8,
                child: Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'تم إلغاء انتظار تسجيل الدخول من المتصفح.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(_flow.retry),
                          child: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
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
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 12),
                            const Text(
                              'جاري تأكيد تسجيل الدخول...',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            // A dismissed browser prompt must never leave the
                            // user stuck behind a spinner.
                            TextButton(
                              onPressed: () {
                                _retryTimer?.cancel();
                                setState(() {
                                  _flow.cancel();
                                  _confirming = false;
                                });
                              },
                              child: const Text('إلغاء'),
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
