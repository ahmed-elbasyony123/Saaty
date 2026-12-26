import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'app/saaty_app.dart';
import 'platform/desktop/desktop_shell_policy.dart';
import 'platform/desktop/desktop_window_service.dart';
import 'platform/platform.dart';
import 'services/app_log.dart';
import 'services/update_check_service.dart';

export 'app/saaty_app.dart';

const String _kSentryDsn = String.fromEnvironment(
  'SENTRY_DSN',
  defaultValue: '',
);

final RegExp _bearerTokenPattern = RegExp(
  r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
  caseSensitive: false,
);

String _redactTokens(String input) =>
    input.replaceAll(_bearerTokenPattern, 'Bearer [REDACTED]');

SentryEvent? _scrubSentryEvent(SentryEvent event, Hint hint) {
  final req = event.request;
  if (req != null && req.headers.isNotEmpty) {
    final cleaned = Map<String, String>.from(req.headers);
    for (final key in List<String>.from(cleaned.keys)) {
      final lower = key.toLowerCase();
      if (lower == 'authorization' || lower == 'apikey' || lower == 'cookie') {
        cleaned[key] = '[REDACTED]';
      }
    }
    event.request = req.copyWith(headers: cleaned);
  }
  final message = event.message;
  if (message != null) {
    event.message = message.copyWith(
      formatted: _redactTokens(message.formatted),
      template:
          message.template == null ? null : _redactTokens(message.template!),
    );
  }
  final breadcrumbs = event.breadcrumbs;
  if (breadcrumbs != null && breadcrumbs.isNotEmpty) {
    event.breadcrumbs = [
      for (final b in breadcrumbs)
        b.message == null ? b : b.copyWith(message: _redactTokens(b.message!)),
    ];
  }
  return event;
}

void _configureErrorUi() {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    logError('flutterError', details.exception, details.stack);
  };
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: const Color(0xFFF8F7F4),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline, size: 48, color: Color(0xFF0F766E)),
              const SizedBox(height: 12),
              const Text(
                'حدث خطأ غير متوقع في عرض هذه الشاشة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (kDebugMode)
                Text(
                  details.exceptionAsString(),
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
            ],
          ),
        ),
      ),
    );
  };
}

/// Initializes the desktop SQLite factory before the first `DatabaseService`
/// read. A failure is logged and the app still starts, so the storage error
/// surfaces through the normal error UI instead of a blank window.
Future<void> _prepareDesktopStorage(
  PlatformCapabilities capabilities,
) async {
  if (!capabilities.isDesktop) return;
  try {
    await DesktopDatabaseInitializer.initialize();
  } catch (error, stack) {
    logError('desktopDatabaseInit', error, stack);
  }
}

Future<void> main(List<String> args) async {
  final capabilities = PlatformCapabilities.current();
  final launch = DesktopLaunchArgs.parse(args);
  AppDependencies.current = AppDependencies.forCapabilities(
    capabilities,
    // An auto-start passes --minimized, so the window is never shown and the
    // app comes up in the tray instead.
    window: capabilities.isDesktop
        ? DesktopWindowService(startHidden: launch.minimized)
        : null,
  );

  Future<void> startApp() async {
    _configureErrorUi();
    await _prepareDesktopStorage(capabilities);
    runApp(const SaatyApp());
  }

  if (_kSentryDsn.trim().isNotEmpty) {
    await SentryFlutter.init(
      (options) {
        options.dsn = _kSentryDsn.trim();
        options.tracesSampleRate = 0.1;
        options.release = 'saaty_journal@$kCurrentAppVersion+$kCurrentAppBuild';
        options.environment = kReleaseMode ? 'production' : 'development';
        options.beforeSend = _scrubSentryEvent;
      },
      appRunner: () {
        sentryEnabled = true;
        return startApp();
      },
    );
    return;
  }

  unawaited(
    runZonedGuarded(
      () async {
        WidgetsFlutterBinding.ensureInitialized();
        await startApp();
      },
      (error, stack) {
        logError('uncaughtAsync', error, stack);
      },
    ),
  );
}
