import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Set to true by `main()` after `SentryFlutter.init` succeeds.
bool sentryEnabled = false;

/// Logs caught errors in debug/profile builds and forwards them to Sentry when
/// crash reporting is configured via `--dart-define=SENTRY_DSN=...`.
void logError(String scope, Object error, [StackTrace? stack]) {
  if (kDebugMode) {
    debugPrint('[Saaty][$scope] $error');
    if (stack != null) debugPrintStack(stackTrace: stack, maxFrames: 8);
  }
  if (sentryEnabled) {
    unawaited(
      Sentry.captureException(
        error,
        stackTrace: stack,
        hint: Hint.withMap({'scope': scope}),
      ),
    );
  }
}
