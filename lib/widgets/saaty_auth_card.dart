import 'dart:async';

import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/platform.dart';
import '../services/clerk_auth_service.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import 'clerk_account_card.dart';

/// Modes of Saaty's self-contained Arabic authentication card.
enum SaatyAuthMode {
  signIn,
  signUp,
  verifyEmail,
  forgotPasswordRequest,
  forgotPasswordReset,
}

/// Resolves the active [SaatyPalette] for [context], preserving both the
/// brightness and the user's selected accent even when the login screen is
/// pushed onto the root [Navigator] outside `MainShell`'s [SaatyPaletteScope].
SaatyPalette resolveSaatyAuthPalette(BuildContext context) {
  final scope = context
      .dependOnInheritedWidgetOfExactType<SaatyPaletteScope>();
  if (scope != null) return scope.palette;

  final theme = Theme.of(context);
  final brightness = theme.brightness;
  final base = SaatyPalette.of(brightness);
  final table = brightness == Brightness.dark
      ? SaatyAccents.dark
      : SaatyAccents.light;
  final primary = theme.colorScheme.primary;
  for (final accent in table.values) {
    if (accent.graphical.toARGB32() == primary.toARGB32()) {
      return base.withAccent(accent);
    }
  }
  return base;
}

/// Maps Clerk errors, platform exceptions, and cancellations into clear Arabic
/// copy without exposing raw English SDK strings.
String mapSaatyAuthErrorToArabic(Object error) {
  if (error is SaatyAuthException) {
    switch (error.code) {
      case SaatyAuthErrorCode.cancelled:
        return 'تم إلغاء عملية تسجيل الدخول.';
      case SaatyAuthErrorCode.secondFactorRequired:
        return 'يتطلب هذا الحساب التحقق بخطوتين غير المدعوم حالياً في التطبيق. جرّب حساب Google أو تواصل مع الدعم.';
      case SaatyAuthErrorCode.clientTrustRequired:
        return 'يتطلب هذا الجهاز تحققاً إضافياً غير مدعوم حالياً في التطبيق. جرّب حساب Google.';
      case SaatyAuthErrorCode.missingRequiredFields:
        return 'تعذّر إكمال إنشاء الحساب لأن هناك حقلاً مطلوباً ناقصاً. تأكد من البيانات وحاول مرة أخرى.';
      case SaatyAuthErrorCode.passwordResetNotStarted:
        return 'تعذّر إرسال رمز استعادة كلمة المرور. تأكد من البريد الإلكتروني وحاول مرة أخرى.';
      case SaatyAuthErrorCode.googleSignInIncomplete:
        return 'لم يكتمل تسجيل الدخول بحساب Google. حاول مرة أخرى أو استخدم البريد الإلكتروني.';
      case SaatyAuthErrorCode.unsupported:
        return 'هذه الطريقة غير متاحة حالياً. جرّب حساب Google أو البريد الإلكتروني.';
    }
  }

  if (error is clerk.ClerkError) {
    switch (error.code) {
      case clerk.ClerkErrorCode.passwordMatchError:
        return 'كلمتا المرور غير متطابقتين.';
      case clerk.ClerkErrorCode.noInitialCodeHasBeenSetUpToResend:
        return 'لا يوجد رمز تحقق نشط لإعادة إرساله. ابدأ الخطوة من جديد.';
      case clerk.ClerkErrorCode.tooManyRetries:
        return 'محاولات كثيرة متتالية. انتظر قليلاً ثم حاول مرة أخرى.';
      case clerk.ClerkErrorCode.passwordResetStrategyError:
        return 'استعادة كلمة المرور عبر البريد الإلكتروني غير مفعّلة حالياً.';
      case clerk.ClerkErrorCode.legalAcceptanceRequired:
        return 'يتطلب إنشاء الحساب الموافقة على الشروط.';
      default:
        break;
    }

    final firstCode = error.errors?.error.code?.toLowerCase();
    if (firstCode != null) {
      final mapped = _mapClerkServerCode(firstCode);
      if (mapped != null) return mapped;
    }
    final allErrors = error.errors?.errors;
    if (allErrors != null) {
      for (final item in allErrors) {
        final mapped = _mapClerkServerCode(item.code?.toLowerCase() ?? '');
        if (mapped != null) return mapped;
      }
    }

    final raw = '${error.message} ${error.argument ?? ''}'.toLowerCase();
    final mappedByText = _mapErrorText(raw);
    if (mappedByText != null) return mappedByText;
  }

  if (error is TimeoutException) {
    return 'انتهت مهلة الاتصال. تحقق من الإنترنت وحاول مرة أخرى.';
  }

  final raw = error.toString().toLowerCase();
  final mappedByText = _mapErrorText(raw);
  if (mappedByText != null) return mappedByText;

  return 'حدث خطأ أثناء تسجيل الدخول. تأكد من البيانات وحاول مرة أخرى.';
}

String? _mapClerkServerCode(String code) {
  switch (code) {
    case 'form_password_incorrect':
    case 'invalid_password':
      return 'كلمة المرور غير صحيحة. حاول مرة أخرى.';
    case 'form_identifier_not_found':
      return 'لا يوجد حساب مسجّل بهذا البريد الإلكتروني.';
    case 'form_identifier_exists':
      return 'هذا البريد الإلكتروني مسجّل بالفعل. جرّب تسجيل الدخول.';
    case 'form_password_pwned':
      return 'كلمة المرور هذه شائعة أو غير آمنة. اختر كلمة مرور أقوى.';
    case 'form_password_length_too_short':
      return 'كلمة المرور قصيرة جداً. اختر كلمة مرور أطول.';
    case 'form_password_validation_failed':
      return 'كلمة المرور لا تستوفي متطلبات الأمان المطلوبة.';
    case 'form_param_format_invalid':
      return 'صيغة البريد الإلكتروني غير صحيحة.';
    case 'form_code_incorrect':
      return 'رمز التحقق غير صحيح. تأكد من الأرقام وحاول مرة أخرى.';
    case 'verification_expired':
      return 'انتهت صلاحية رمز التحقق. اطلب رمزاً جديداً.';
    case 'verification_failed':
    case 'verification_max_attempts_reached':
      return 'تعذّر التحقق من الرمز بعد عدة محاولات. اطلب رمزاً جديداً.';
    case 'too_many_requests':
    case 'rate_limit_exceeded':
      return 'محاولات كثيرة متتالية. انتظر قليلاً ثم حاول مرة أخرى.';
    case 'session_exists':
      return 'أنت مسجّل الدخول بالفعل.';
    case 'user_locked':
      return 'تم تقييد هذا الحساب مؤقتاً لأسباب أمنية. حاول لاحقاً.';
    case 'user_banned':
      return 'لا يمكن تسجيل الدخول إلى هذا الحساب حالياً.';
    case 'form_param_nil':
    case 'form_param_missing':
      return 'يرجى تعبئة جميع الحقول المطلوبة.';
    case 'oauth_access_denied':
    case 'access_denied':
      return 'تم إلغاء تسجيل الدخول بحساب Google.';
    case 'network_error':
      return 'تعذّر الاتصال بالإنترنت. تحقق من الشبكة وحاول مرة أخرى.';
    case 'strategy_for_user_invalid':
    case 'authentication_invalid':
      return 'طريقة الدخول هذه غير مناسبة لهذا الحساب. جرّب حساب Google أو استعد كلمة المرور.';
    default:
      return null;
  }
}

String? _mapErrorText(String raw) {
  if (raw.contains('apiexception: 10') || raw.contains('developer_error')) {
    return 'إعدادات تسجيل الدخول بحساب Google غير مكتملة على هذا الجهاز.';
  }
  if (raw.contains('sign_in_cancelled') ||
      raw.contains('user_cancelled') ||
      raw.contains('user_canceled') ||
      raw.contains('access_denied') ||
      raw.contains('cancelled') ||
      raw.contains('canceled') ||
      raw.contains('aborted')) {
    return 'تم إلغاء عملية تسجيل الدخول.';
  }
  if (raw.contains('socketexception') ||
      raw.contains('failed host lookup') ||
      raw.contains('connection refused') ||
      raw.contains('connection reset') ||
      raw.contains('network is unreachable') ||
      raw.contains('clientexception') ||
      raw.contains('timeout')) {
    return 'تعذّر الاتصال بالإنترنت. تحقق من الشبكة وحاول مرة أخرى.';
  }
  if (raw.contains('form_password_incorrect') ||
      raw.contains('incorrect password')) {
    return 'كلمة المرور غير صحيحة. حاول مرة أخرى.';
  }
  if (raw.contains('couldn\'t find your account') ||
      raw.contains('identifier_not_found')) {
    return 'لا يوجد حساب مسجّل بهذا البريد الإلكتروني.';
  }
  if (raw.contains('already taken') || raw.contains('identifier_exists')) {
    return 'هذا البريد الإلكتروني مسجّل بالفعل. جرّب تسجيل الدخول.';
  }
  if (raw.contains('pwned') || raw.contains('data breach')) {
    return 'كلمة المرور هذه شائعة أو غير آمنة. اختر كلمة مرور أقوى.';
  }
  if (raw.contains('incorrect code') || raw.contains('code_incorrect')) {
    return 'رمز التحقق غير صحيح. تأكد من الأرقام وحاول مرة أخرى.';
  }
  if (raw.contains('expired')) {
    return 'انتهت صلاحية رمز التحقق. اطلب رمزاً جديداً.';
  }
  if (raw.contains('too many requests') ||
      raw.contains('too many times') ||
      raw.contains('try again later') ||
      raw.contains('rate limit') ||
      raw.contains('429')) {
    return 'محاولات كثيرة متتالية. انتظر قليلاً ثم حاول مرة أخرى.';
  }
  return null;
}

/// Self-contained Arabic RTL sign-in card covering exactly two methods:
/// Google (native ID token on Android, browser OAuth on Windows) and
/// Email & Password (sign in, sign up + email verification code, reset).
class SaatyAuthCard extends StatefulWidget {
  const SaatyAuthCard({
    super.key,
    required this.session,
    this.onSignedIn,
    this.googleIdTokenProviderOverride,
    this.nativeGoogleSignInEnabledOverride,
    this.onBrowserOAuthStarted,
    this.initialMode = SaatyAuthMode.signIn,
    this.externalBanner,
  });

  final ClerkSignInSession session;
  final VoidCallback? onSignedIn;
  final GoogleIdTokenProvider? googleIdTokenProviderOverride;
  final bool? nativeGoogleSignInEnabledOverride;

  /// Fired right before opening the external browser for Google OAuth so the
  /// host screen only expects a browser return when one was actually launched.
  final VoidCallback? onBrowserOAuthStarted;
  final SaatyAuthMode initialMode;

  /// Optional status/cancel banner passed from the hosting screen (e.g.
  /// browser OAuth cancellation notice), rendered inside the card column.
  final Widget? externalBanner;

  @override
  State<SaatyAuthCard> createState() => _SaatyAuthCardState();
}

class _SaatyAuthCardState extends State<SaatyAuthCard> {
  static final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  late SaatyAuthMode _mode;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _codeController = TextEditingController();

  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();
  final _codeFocus = FocusNode();

  bool _busy = false;
  bool _googleBusy = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String? _errorMessage;
  String? _infoMessage;
  String _pendingEmail = '';
  int _resendCooldownSeconds = 0;
  Timer? _resendTimer;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  GoogleIdTokenProvider get _googleIdTokenProvider =>
      widget.googleIdTokenProviderOverride ??
      AppDependencies.current.googleIdToken;

  bool get _useNativeGoogle {
    if (!_isAndroid) return false;
    final flagEnabled =
        widget.nativeGoogleSignInEnabledOverride ??
        ClerkAuthService.nativeGoogleSignInEnabled;
    return flagEnabled &&
        widget.session.supportsGoogleIdToken &&
        _googleIdTokenProvider.isConfigured;
  }

  bool get _useBrowserGoogle => widget.session.supportsGoogleOAuth;

  bool get _showGoogleButton =>
      (_mode == SaatyAuthMode.signIn || _mode == SaatyAuthMode.signUp) &&
      (_useNativeGoogle || _useBrowserGoogle);

  bool get _isAnyBusy => _busy || _googleBusy;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _codeController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendCooldownSeconds = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _resendCooldownSeconds = 0);
      } else {
        setState(() => _resendCooldownSeconds--);
      }
    });
  }

  void _switchMode(
    SaatyAuthMode next, {
    String? info,
    bool clearPassword = true,
    bool clearCode = true,
    bool resetRemoteFlow = false,
  }) {
    if (resetRemoteFlow) {
      unawaited(widget.session.resetAuthFlow().catchError((_) {}));
    }
    if (clearPassword) {
      _passwordController.clear();
      _confirmPasswordController.clear();
    }
    if (clearCode) {
      _codeController.clear();
    }
    setState(() {
      _mode = next;
      _errorMessage = null;
      _infoMessage = info;
    });
  }

  String? _validateEmail(String raw) {
    final email = raw.trim();
    if (email.isEmpty) {
      return 'أدخل بريدك الإلكتروني.';
    }
    if (!_emailRe.hasMatch(email)) {
      return 'صيغة البريد الإلكتروني غير صحيحة.';
    }
    return null;
  }

  String? _validateNewPassword(String password, String confirmation) {
    if (password.isEmpty) {
      return 'أدخل كلمة المرور.';
    }
    final settings = widget.session.passwordSettings;
    final minLength = settings != null && settings.minLength > 0
        ? settings.minLength
        : widget.session.minPasswordLength;
    if (minLength > 0 && password.length < minLength) {
      return 'كلمة المرور يجب أن تكون $minLength أحرف على الأقل.';
    }
    if (settings != null) {
      if (settings.maxLength > 0 && password.length > settings.maxLength) {
        return 'كلمة المرور يجب ألا تتجاوز ${settings.maxLength} حرفاً.';
      }
      if (!settings.meetsLowerCaseCriteria(password)) {
        return 'كلمة المرور يجب أن تحتوي على حرف إنجليزي صغير.';
      }
      if (!settings.meetsUpperCaseCriteria(password)) {
        return 'كلمة المرور يجب أن تحتوي على حرف إنجليزي كبير.';
      }
      if (!settings.meetsNumberCriteria(password)) {
        return 'كلمة المرور يجب أن تحتوي على رقم واحد على الأقل.';
      }
      if (!settings.meetsSpecialCharCriteria(password)) {
        return 'كلمة المرور يجب أن تحتوي على رمز خاص واحد على الأقل.';
      }
    }
    if (confirmation.isEmpty) {
      return 'أعد إدخال كلمة المرور للتأكيد.';
    }
    if (password != confirmation) {
      return 'كلمتا المرور غير متطابقتين.';
    }
    return null;
  }

  String? _validateCode(String raw) {
    final code = raw.trim();
    if (code.isEmpty) {
      return 'أدخل رمز التحقق المرسل إلى بريدك الإلكتروني.';
    }
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      return 'رمز التحقق يجب أن يتكون من 6 أرقام.';
    }
    return null;
  }

  Future<void> _submitCurrentForm() async {
    if (_isAnyBusy) return;
    switch (_mode) {
      case SaatyAuthMode.signIn:
        await _handleSignIn();
      case SaatyAuthMode.signUp:
        await _handleSignUp();
      case SaatyAuthMode.verifyEmail:
        await _handleVerifyEmail();
      case SaatyAuthMode.forgotPasswordRequest:
        await _handleForgotPasswordRequest();
      case SaatyAuthMode.forgotPasswordReset:
        await _handleForgotPasswordReset();
    }
  }

  Future<void> _handleSignIn() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final emailError = _validateEmail(email);
    if (emailError != null) {
      setState(() {
        _errorMessage = emailError;
        _infoMessage = null;
      });
      return;
    }
    if (password.isEmpty) {
      setState(() {
        _errorMessage = 'أدخل كلمة المرور.';
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      await widget.session.signInWithEmailPassword(
        email: email,
        password: password,
      );
      if (!mounted) return;
      if (widget.session.hasUser) {
        widget.onSignedIn?.call();
        return;
      }
      setState(() {
        _errorMessage =
            'لم يكتمل تسجيل الدخول. تأكد من البيانات أو حاول مرة أخرى.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = mapSaatyAuthErrorToArabic(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleSignUp() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmPasswordController.text;
    final emailError = _validateEmail(email);
    if (emailError != null) {
      setState(() {
        _errorMessage = emailError;
        _infoMessage = null;
      });
      return;
    }
    final passwordError = _validateNewPassword(password, confirm);
    if (passwordError != null) {
      setState(() {
        _errorMessage = passwordError;
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      final step = await widget.session.signUpWithEmailPassword(
        email: email,
        password: password,
        passwordConfirmation: confirm,
      );
      if (!mounted) return;
      if (widget.session.hasUser || step == EmailSignUpStep.signedIn) {
        widget.onSignedIn?.call();
        return;
      }
      _pendingEmail = email;
      _startResendCooldown();
      _switchMode(
        SaatyAuthMode.verifyEmail,
        info: 'أرسلنا رمز التحقق إلى بريدك الإلكتروني.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = mapSaatyAuthErrorToArabic(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleVerifyEmail() async {
    final code = _codeController.text.trim();
    final codeError = _validateCode(code);
    if (codeError != null) {
      setState(() {
        _errorMessage = codeError;
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      await widget.session.verifySignUpEmailCode(code: code);
      if (!mounted) return;
      if (widget.session.hasUser) {
        widget.onSignedIn?.call();
        return;
      }
      setState(() {
        _errorMessage = 'تعذّر إكمال التحقق. تأكد من الرمز وحاول مرة أخرى.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = mapSaatyAuthErrorToArabic(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleForgotPasswordRequest() async {
    final email = _emailController.text.trim();
    final emailError = _validateEmail(email);
    if (emailError != null) {
      setState(() {
        _errorMessage = emailError;
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      await widget.session.startPasswordReset(email: email);
      if (!mounted) return;
      _pendingEmail = email;
      _startResendCooldown();
      _switchMode(
        SaatyAuthMode.forgotPasswordReset,
        info: 'أرسلنا رمز الاستعادة إلى بريدك الإلكتروني.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = mapSaatyAuthErrorToArabic(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleForgotPasswordReset() async {
    final code = _codeController.text.trim();
    final newPassword = _passwordController.text;
    final confirm = _confirmPasswordController.text;
    final codeError = _validateCode(code);
    if (codeError != null) {
      setState(() {
        _errorMessage = codeError;
        _infoMessage = null;
      });
      return;
    }
    final passwordError = _validateNewPassword(newPassword, confirm);
    if (passwordError != null) {
      setState(() {
        _errorMessage = passwordError;
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      final email = _pendingEmail.isNotEmpty
          ? _pendingEmail
          : _emailController.text.trim();
      await widget.session.completePasswordReset(
        email: email,
        code: code,
        newPassword: newPassword,
      );
      if (!mounted) return;
      if (widget.session.hasUser) {
        widget.onSignedIn?.call();
        return;
      }
      setState(() {
        _errorMessage =
            'تعذّر تعيين كلمة المرور الجديدة. تأكد من الرمز وحاول مرة أخرى.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = mapSaatyAuthErrorToArabic(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleResendCode() async {
    if (_isAnyBusy || _resendCooldownSeconds > 0) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      await widget.session.resendEmailCode(
        isPasswordReset: _mode == SaatyAuthMode.forgotPasswordReset,
      );
      if (!mounted) return;
      _startResendCooldown();
      setState(() => _infoMessage = 'تم إرسال رمز جديد إلى بريدك الإلكتروني.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = mapSaatyAuthErrorToArabic(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _isUserCancellationError(Object error) {
    if (error is SaatyAuthException) {
      return error.code == SaatyAuthErrorCode.cancelled;
    }
    final raw = error.toString().toLowerCase();
    return raw.contains('sign_in_cancelled') ||
        raw.contains('user_cancelled') ||
        raw.contains('user_canceled') ||
        raw.contains('access_denied') ||
        raw.contains('cancelled') ||
        raw.contains('canceled') ||
        raw.contains('aborted');
  }

  bool _isRateLimitError(Object error) {
    if (error is clerk.ClerkError &&
        error.code == clerk.ClerkErrorCode.tooManyRetries) {
      return true;
    }
    final raw = error.toString().toLowerCase();
    return raw.contains('too many requests') ||
        raw.contains('too many times') ||
        raw.contains('try again later') ||
        raw.contains('rate limit') ||
        raw.contains('429');
  }

  Future<void> _openBrowserGoogleFallback() async {
    widget.onBrowserOAuthStarted?.call();
    await widget.session.signInWithGoogleBrowser(context);
    if (!mounted) return;
    if (widget.session.hasUser) {
      widget.onSignedIn?.call();
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isAnyBusy) return;
    setState(() {
      _googleBusy = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      if (_useNativeGoogle) {
        GoogleIdTokenResult? result;
        try {
          result = await _googleIdTokenProvider.requestIdToken();
        } catch (e) {
          if (!mounted) return;
          if (!_isUserCancellationError(e) && _useBrowserGoogle) {
            await _openBrowserGoogleFallback();
            return;
          }
          rethrow;
        }
        if (!mounted) return;
        if (result == null) {
          // User dismissed the Android account picker — stay calm and quiet.
          return;
        }
        try {
          await widget.session.signInWithGoogleIdToken(result);
        } catch (e) {
          if (!mounted) return;
          if (!_isUserCancellationError(e) &&
              !_isRateLimitError(e) &&
              _useBrowserGoogle) {
            await _openBrowserGoogleFallback();
            return;
          }
          rethrow;
        }
        if (!mounted) return;
        if (widget.session.hasUser) {
          widget.onSignedIn?.call();
          return;
        }
        if (_useBrowserGoogle) {
          await _openBrowserGoogleFallback();
          return;
        }
        setState(() {
          _errorMessage = mapSaatyAuthErrorToArabic(
            const SaatyAuthException(SaatyAuthErrorCode.googleSignInIncomplete),
          );
        });
      } else if (_useBrowserGoogle) {
        await _openBrowserGoogleFallback();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = mapSaatyAuthErrorToArabic(e));
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  String get _title => switch (_mode) {
    SaatyAuthMode.signIn => 'تسجيل الدخول إلى ساعتي',
    SaatyAuthMode.signUp => 'إنشاء حساب جديد',
    SaatyAuthMode.verifyEmail => 'تأكيد البريد الإلكتروني',
    SaatyAuthMode.forgotPasswordRequest => 'استعادة كلمة المرور',
    SaatyAuthMode.forgotPasswordReset => 'تعيين كلمة مرور جديدة',
  };

  String get _subtitle => switch (_mode) {
    SaatyAuthMode.signIn => 'سجّل دخولك لمزامنة يومياتك وجلساتك عبر أجهزتك.',
    SaatyAuthMode.signUp =>
      'أنشئ حساباً جديداً باستخدام بريدك الإلكتروني أو حساب Google.',
    SaatyAuthMode.verifyEmail => 'أدخل الرمز المكوّن من 6 أرقام الذي أرسلناه إلى',
    SaatyAuthMode.forgotPasswordRequest =>
      'أدخل بريدك الإلكتروني وسنرسل لك رمزاً لإعادة تعيين كلمة المرور.',
    SaatyAuthMode.forgotPasswordReset =>
      'أدخل رمز الاستعادة مع كلمة المرور الجديدة لحساب',
  };

  String get _primaryLabel => switch (_mode) {
    SaatyAuthMode.signIn => _busy ? 'جاري تسجيل الدخول...' : 'تسجيل الدخول',
    SaatyAuthMode.signUp => _busy ? 'جاري إنشاء الحساب...' : 'إنشاء الحساب',
    SaatyAuthMode.verifyEmail => _busy ? 'جاري التحقق...' : 'تأكيد الرمز',
    SaatyAuthMode.forgotPasswordRequest =>
      _busy ? 'جاري الإرسال...' : 'إرسال رمز الاستعادة',
    SaatyAuthMode.forgotPasswordReset =>
      _busy ? 'جاري التغيير...' : 'تغيير كلمة المرور',
  };

  InputDecoration _fieldDecoration(
    SaatyPalette palette,
    Brightness brightness, {
    required String hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    final borderRadius = BorderRadius.circular(SaatyShape.rowRadius);
    final errorColor = brightness == Brightness.dark
        ? const Color(0xFFF87171)
        : const Color(0xFFDC2626);
    return InputDecoration(
      hintText: hint,
      hintStyle: SaatyType.bodyStyle(palette.inkTertiary, size: 13.5),
      filled: true,
      fillColor: palette.sidebar,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      prefixIcon: Icon(prefixIcon, size: 20, color: palette.inkTertiary),
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: borderRadius,
        borderSide: BorderSide(color: palette.border, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: borderRadius,
        borderSide: BorderSide(color: palette.border, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: borderRadius,
        borderSide: BorderSide(color: palette.accent, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: borderRadius,
        borderSide: BorderSide(color: errorColor, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: borderRadius,
        borderSide: BorderSide(color: errorColor, width: 1.6),
      ),
    );
  }

  Widget _buildFieldLabel(String text, SaatyPalette palette, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: trailing == null
          ? Text(
              text,
              style: SaatyType.labelStyle(palette.inkPrimary, size: 13),
            )
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  text,
                  style: SaatyType.labelStyle(palette.inkPrimary, size: 13),
                ),
                trailing,
              ],
            ),
    );
  }

  Widget _buildEmailField(
    SaatyPalette palette,
    Brightness brightness, {
    required bool autofocus,
    required TextInputAction textInputAction,
    required VoidCallback onSubmitted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFieldLabel('البريد الإلكتروني', palette),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            key: const Key('saaty-auth-email-field'),
            controller: _emailController,
            focusNode: _emailFocus,
            enabled: !_isAnyBusy,
            autofocus: autofocus,
            keyboardType: TextInputType.emailAddress,
            textInputAction: textInputAction,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.email],
            style: SaatyType.bodyStyle(palette.inkPrimary, size: 14),
            decoration: _fieldDecoration(
              palette,
              brightness,
              hint: 'name@example.com',
              prefixIcon: Icons.mail_outline_rounded,
            ),
            onSubmitted: (_) => onSubmitted(),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField(
    SaatyPalette palette,
    Brightness brightness, {
    required Key fieldKey,
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    required bool obscure,
    required VoidCallback onToggleObscure,
    required Iterable<String> autofillHints,
    required TextInputAction textInputAction,
    required VoidCallback onSubmitted,
    Widget? labelTrailing,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFieldLabel(label, palette, trailing: labelTrailing),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            key: fieldKey,
            controller: controller,
            focusNode: focusNode,
            enabled: !_isAnyBusy,
            obscureText: obscure,
            textInputAction: textInputAction,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: autofillHints,
            style: SaatyType.bodyStyle(palette.inkPrimary, size: 14),
            decoration: _fieldDecoration(
              palette,
              brightness,
              hint: '••••••••',
              prefixIcon: Icons.lock_outline_rounded,
              suffixIcon: IconButton(
                tooltip: obscure ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                onPressed: onToggleObscure,
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                  color: palette.inkTertiary,
                ),
              ),
            ),
            onSubmitted: (_) => onSubmitted(),
          ),
        ),
      ],
    );
  }

  Widget _buildCodeField(
    SaatyPalette palette,
    Brightness brightness, {
    required bool autofocus,
    required TextInputAction textInputAction,
    required VoidCallback onSubmitted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFieldLabel('رمز التحقق (6 أرقام)', palette),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            key: const Key('saaty-auth-code-field'),
            controller: _codeController,
            focusNode: _codeFocus,
            enabled: !_isAnyBusy,
            autofocus: autofocus,
            keyboardType: TextInputType.number,
            textInputAction: textInputAction,
            textAlign: TextAlign.center,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            autofillHints: const [AutofillHints.oneTimeCode],
            style: SaatyType.clockStyle(
              palette.inkPrimary,
              size: 20,
              weight: SaatyType.heading,
            ).copyWith(letterSpacing: 8),
            decoration: _fieldDecoration(
              palette,
              brightness,
              hint: '000000',
              prefixIcon: Icons.pin_outlined,
            ),
            onSubmitted: (_) => onSubmitted(),
          ),
        ),
      ],
    );
  }

  Widget _buildGoogleButton(SaatyPalette palette) {
    return SizedBox(
      height: 48,
      child: OutlinedButton(
        key: const Key('saaty-google-sign-in-button'),
        onPressed: _isAnyBusy ? null : _handleGoogleSignIn,
        style: OutlinedButton.styleFrom(
          backgroundColor: palette.card,
          foregroundColor: palette.inkPrimary,
          side: BorderSide(color: palette.border, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
          ),
          overlayColor: palette.hover,
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_googleBusy)
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: palette.accent,
                ),
              )
            else
              const SizedBox(
                width: 18,
                height: 18,
                child: CustomPaint(painter: _GoogleLogoPainter()),
              ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                _googleBusy
                    ? 'جاري الاتصال بـ Google...'
                    : 'المتابعة بحساب Google',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SaatyType.labelStyle(palette.inkPrimary, size: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBanner({
    required Key key,
    required IconData icon,
    required String message,
    required Color tone,
    required Brightness brightness,
    VoidCallback? onDismiss,
  }) {
    final bg = tone.withValues(
      alpha: brightness == Brightness.dark ? 0.16 : 0.09,
    );
    final border = tone.withValues(alpha: 0.38);
    final textColor = brightness == Brightness.dark
        ? Color.lerp(tone, Colors.white, 0.38)!
        : Color.lerp(tone, Colors.black, 0.28)!;
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: textColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: SaatyType.bodyStyle(textColor, size: 12.5),
            ),
          ),
          if (onDismiss != null)
            InkWell(
              onTap: onDismiss,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(Icons.close_rounded, size: 16, color: textColor),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFormFields(
    SaatyPalette palette,
    Brightness brightness, {
    required bool isDesktop,
  }) {
    switch (_mode) {
      case SaatyAuthMode.signIn:
        return Column(
          key: const ValueKey(SaatyAuthMode.signIn),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildEmailField(
              palette,
              brightness,
              autofocus: isDesktop,
              textInputAction: TextInputAction.next,
              onSubmitted: () => _passwordFocus.requestFocus(),
            ),
            const SizedBox(height: 14),
            _buildPasswordField(
              palette,
              brightness,
              fieldKey: const Key('saaty-auth-password-field'),
              label: 'كلمة المرور',
              controller: _passwordController,
              focusNode: _passwordFocus,
              obscure: _obscurePassword,
              onToggleObscure: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onSubmitted: _submitCurrentForm,
              labelTrailing: widget.session.supportsPasswordReset
                  ? InkWell(
                      key: const Key('saaty-auth-forgot-link'),
                      onTap: _isAnyBusy
                          ? null
                          : () => _switchMode(
                              SaatyAuthMode.forgotPasswordRequest,
                              resetRemoteFlow: true,
                            ),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          'نسيت كلمة المرور؟',
                          style: SaatyType.labelStyle(
                            palette.accentText,
                            size: 12,
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        );

      case SaatyAuthMode.signUp:
        return Column(
          key: const ValueKey(SaatyAuthMode.signUp),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildEmailField(
              palette,
              brightness,
              autofocus: isDesktop,
              textInputAction: TextInputAction.next,
              onSubmitted: () => _passwordFocus.requestFocus(),
            ),
            const SizedBox(height: 14),
            _buildPasswordField(
              palette,
              brightness,
              fieldKey: const Key('saaty-auth-password-field'),
              label: 'كلمة المرور',
              controller: _passwordController,
              focusNode: _passwordFocus,
              obscure: _obscurePassword,
              onToggleObscure: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              onSubmitted: () => _confirmFocus.requestFocus(),
            ),
            const SizedBox(height: 14),
            _buildPasswordField(
              palette,
              brightness,
              fieldKey: const Key('saaty-auth-confirm-password-field'),
              label: 'تأكيد كلمة المرور',
              controller: _confirmPasswordController,
              focusNode: _confirmFocus,
              obscure: _obscureConfirm,
              onToggleObscure: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onSubmitted: _submitCurrentForm,
            ),
          ],
        );

      case SaatyAuthMode.verifyEmail:
        return Column(
          key: const ValueKey(SaatyAuthMode.verifyEmail),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildCodeField(
              palette,
              brightness,
              autofocus: isDesktop,
              textInputAction: TextInputAction.done,
              onSubmitted: _submitCurrentForm,
            ),
          ],
        );

      case SaatyAuthMode.forgotPasswordRequest:
        return Column(
          key: const ValueKey(SaatyAuthMode.forgotPasswordRequest),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildEmailField(
              palette,
              brightness,
              autofocus: isDesktop,
              textInputAction: TextInputAction.done,
              onSubmitted: _submitCurrentForm,
            ),
          ],
        );

      case SaatyAuthMode.forgotPasswordReset:
        return Column(
          key: const ValueKey(SaatyAuthMode.forgotPasswordReset),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildCodeField(
              palette,
              brightness,
              autofocus: isDesktop,
              textInputAction: TextInputAction.next,
              onSubmitted: () => _passwordFocus.requestFocus(),
            ),
            const SizedBox(height: 14),
            _buildPasswordField(
              palette,
              brightness,
              fieldKey: const Key('saaty-auth-password-field'),
              label: 'كلمة المرور الجديدة',
              controller: _passwordController,
              focusNode: _passwordFocus,
              obscure: _obscurePassword,
              onToggleObscure: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              onSubmitted: () => _confirmFocus.requestFocus(),
            ),
            const SizedBox(height: 14),
            _buildPasswordField(
              palette,
              brightness,
              fieldKey: const Key('saaty-auth-confirm-password-field'),
              label: 'تأكيد كلمة المرور الجديدة',
              controller: _confirmPasswordController,
              focusNode: _confirmFocus,
              obscure: _obscureConfirm,
              onToggleObscure: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onSubmitted: _submitCurrentForm,
            ),
          ],
        );
    }
  }

  Widget _buildModeFooter(SaatyPalette palette) {
    final linkStyle = SaatyType.labelStyle(palette.accentText, size: 13);
    final mutedStyle = SaatyType.bodyStyle(palette.inkTertiary, size: 13);

    switch (_mode) {
      case SaatyAuthMode.signIn:
        return Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Text('ليس لديك حساب؟', style: mutedStyle),
            TextButton(
              key: const Key('saaty-auth-to-signup-link'),
              onPressed: _isAnyBusy
                  ? null
                  : () => _switchMode(
                      SaatyAuthMode.signUp,
                      resetRemoteFlow: true,
                    ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                minimumSize: const Size(0, 36),
              ),
              child: Text('إنشاء حساب', style: linkStyle),
            ),
          ],
        );

      case SaatyAuthMode.signUp:
        return Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Text('لديك حساب بالفعل؟', style: mutedStyle),
            TextButton(
              key: const Key('saaty-auth-to-signin-link'),
              onPressed: _isAnyBusy
                  ? null
                  : () => _switchMode(
                      SaatyAuthMode.signIn,
                      resetRemoteFlow: true,
                    ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                minimumSize: const Size(0, 36),
              ),
              child: Text('تسجيل الدخول', style: linkStyle),
            ),
          ],
        );

      case SaatyAuthMode.verifyEmail:
      case SaatyAuthMode.forgotPasswordReset:
        final canResend = !_isAnyBusy && _resendCooldownSeconds == 0;
        return Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton(
              key: const Key('saaty-auth-resend-code-button'),
              onPressed: canResend ? _handleResendCode : null,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 36),
              ),
              child: Text(
                _resendCooldownSeconds > 0
                    ? 'إعادة الإرسال ($_resendCooldownSeconds)'
                    : 'إعادة إرسال الرمز',
                style: canResend ? linkStyle : mutedStyle,
              ),
            ),
            Text('•', style: mutedStyle),
            TextButton(
              key: const Key('saaty-auth-back-to-signin-link'),
              onPressed: _isAnyBusy
                  ? null
                  : () => _switchMode(
                      _mode == SaatyAuthMode.verifyEmail
                          ? SaatyAuthMode.signUp
                          : SaatyAuthMode.signIn,
                      resetRemoteFlow: true,
                    ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 36),
              ),
              child: Text(
                _mode == SaatyAuthMode.verifyEmail
                    ? 'تغيير البريد الإلكتروني'
                    : 'العودة إلى تسجيل الدخول',
                style: mutedStyle.copyWith(fontWeight: SaatyType.label),
              ),
            ),
          ],
        );

      case SaatyAuthMode.forgotPasswordRequest:
        return Center(
          child: TextButton(
            key: const Key('saaty-auth-back-to-signin-link'),
            onPressed: _isAnyBusy
                ? null
                : () => _switchMode(
                    SaatyAuthMode.signIn,
                    resetRemoteFlow: true,
                  ),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: const Size(0, 36),
            ),
            child: Text('العودة إلى تسجيل الدخول', style: linkStyle),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = resolveSaatyAuthPalette(context);
    final brightness = Theme.of(context).brightness;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isPhone = screenWidth < 600;
    final isDesktop = screenWidth >= 900;
    final errorTone = brightness == Brightness.dark
        ? const Color(0xFFF87171)
        : const Color(0xFFDC2626);
    final displayEmail = _pendingEmail.isNotEmpty
        ? _pendingEmail
        : _emailController.text.trim();
    final showEmailInSubtitle =
        (_mode == SaatyAuthMode.verifyEmail ||
            _mode == SaatyAuthMode.forgotPasswordReset) &&
        displayEmail.isNotEmpty;

    final cardContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Brand emblem
        Align(
          alignment: Alignment.center,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: palette.accent.withValues(
                alpha: brightness == Brightness.dark ? 0.16 : 0.10,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: palette.accent.withValues(alpha: 0.28),
                width: 1,
              ),
            ),
            child: Icon(
              Icons.schedule_rounded,
              color: palette.accentText,
              size: 24,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Heading & subtitle
        Text(
          _title,
          textAlign: TextAlign.center,
          style: SaatyType.headingStyle(palette.inkPrimary, size: 21),
        ),
        const SizedBox(height: 6),
        Text(
          _subtitle,
          textAlign: TextAlign.center,
          style: SaatyType.bodyStyle(palette.inkTertiary, size: 13),
        ),
        if (showEmailInSubtitle) ...[
          const SizedBox(height: 4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              displayEmail,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SaatyType.labelStyle(palette.inkPrimary, size: 13),
            ),
          ),
        ],
        const SizedBox(height: 22),

        // Optional external status banner (e.g. cancelled browser flow)
        if (widget.externalBanner != null) ...[
          widget.externalBanner!,
          const SizedBox(height: 14),
        ],

        // Inline error / status banners inside the card
        if (_errorMessage != null) ...[
          _buildBanner(
            key: const Key('saaty-auth-error-banner'),
            icon: Icons.error_outline_rounded,
            message: _errorMessage!,
            tone: errorTone,
            brightness: brightness,
            onDismiss: () => setState(() => _errorMessage = null),
          ),
          const SizedBox(height: 14),
        ],
        if (_infoMessage != null) ...[
          _buildBanner(
            key: const Key('saaty-auth-info-banner'),
            icon: Icons.check_circle_outline_rounded,
            message: _infoMessage!,
            tone: palette.accent,
            brightness: brightness,
            onDismiss: () => setState(() => _infoMessage = null),
          ),
          const SizedBox(height: 14),
        ],

        // Google button + divider (only in signIn & signUp)
        if (_showGoogleButton) ...[
          _buildGoogleButton(palette),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: Divider(color: palette.border, thickness: 1)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'أو بالبريد الإلكتروني',
                  style: SaatyType.bodyStyle(palette.inkTertiary, size: 12),
                ),
              ),
              Expanded(child: Divider(color: palette.border, thickness: 1)),
            ],
          ),
          const SizedBox(height: 18),
        ],

        // Email/Password or Verification fields
        if (widget.session.supportsPasswordAuth ||
            _mode == SaatyAuthMode.verifyEmail ||
            _mode == SaatyAuthMode.forgotPasswordReset) ...[
          AutofillGroup(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: _buildFormFields(
                  palette,
                  brightness,
                  isDesktop: isDesktop,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Primary CTA button
          SizedBox(
            height: 48,
            child: FilledButton(
              key: const Key('saaty-auth-submit-button'),
              onPressed: _isAnyBusy ? null : _submitCurrentForm,
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: palette.accentOn,
                disabledBackgroundColor: palette.accent.withValues(alpha: 0.6),
                disabledForegroundColor: palette.accentOn,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(SaatyShape.rowRadius),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_busy) ...[
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: palette.accentOn,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Text(
                      _primaryLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SaatyType.labelStyle(
                        palette.accentOn,
                        size: 14.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buildModeFooter(palette),
        ] else ...[
          _buildBanner(
            key: const Key('saaty-auth-password-disabled-banner'),
            icon: Icons.info_outline_rounded,
            message:
                'تسجيل الدخول بالبريد الإلكتروني وكلمة المرور غير مفعّل حالياً.',
            tone: palette.accent,
            brightness: brightness,
          ),
        ],
      ],
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          key: const Key('saaty-auth-card'),
          margin: EdgeInsets.symmetric(
            horizontal: isPhone ? 12 : 16,
            vertical: isPhone ? 12 : 20,
          ),
          padding: EdgeInsets.all(isPhone ? 20 : 28),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
            border: Border.all(
              color: palette.border,
              width: SaatyShape.hairline,
            ),
            boxShadow: brightness == Brightness.light && !isPhone
                ? [
                    BoxShadow(
                      color: const Color(0xFF0B1220).withValues(alpha: 0.045),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: cardContent,
        ),
      ),
    );
  }
}

/// Crisp vector Google "G" mark — avoids bundled binary assets and stays sharp
/// at any display scale in both Light and Dark modes.
class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);
    final radius = w * 0.42;
    final stroke = w * 0.17;
    final rect = Rect.fromCircle(center: center, radius: radius);

    Paint arcPaint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    // Red top arc
    canvas.drawArc(rect, -2.35, 1.85, false, arcPaint(const Color(0xFFEA4335)));
    // Yellow left arc
    canvas.drawArc(rect, 2.35, 1.58, false, arcPaint(const Color(0xFFFBBC05)));
    // Green bottom arc
    canvas.drawArc(rect, 0.78, 1.58, false, arcPaint(const Color(0xFF34A853)));
    // Blue right arc
    canvas.drawArc(rect, -0.18, 0.96, false, arcPaint(const Color(0xFF4285F4)));

    // Blue crossbar
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(w * 0.50, h * 0.42, w * 0.42, stroke),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
