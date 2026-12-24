import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'app/saaty_app.dart';
import 'platform/platform.dart';
import 'services/app_log.dart';
import 'services/update_check_service.dart';

export 'app/saaty_app.dart';

const String _kSentryDsn = String.fromEnvironment(
  'SENTRY_DSN',
  defaultValue: '',
);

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

Future<void> main() async {
  AppDependencies.current = AppDependencies.forCapabilities(
    PlatformCapabilities.current(),
  );
  if (_kSentryDsn.trim().isNotEmpty) {
    await SentryFlutter.init(
      (options) {
        options.dsn = _kSentryDsn.trim();
        options.tracesSampleRate = 0.1;
        options.release = 'saaty_journal@$kCurrentAppVersion+$kCurrentAppBuild';
        options.environment = kReleaseMode ? 'production' : 'development';
      },
      appRunner: () {
        sentryEnabled = true;
        _configureErrorUi();
        runApp(const SaatyApp());
      },
    );
    return;
  }

  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();
      _configureErrorUi();
      runApp(const SaatyApp());
    },
    (error, stack) {
      logError('uncaughtAsync', error, stack);
    },
  );
}
