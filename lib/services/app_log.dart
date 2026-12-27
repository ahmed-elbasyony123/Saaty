import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Set to true by `main()` after `SentryFlutter.init` succeeds.
bool sentryEnabled = false;

/// Logs caught errors and forwards them to Sentry when crash reporting is
/// configured via `--dart-define=SENTRY_DSN=...`.
///
/// The line goes out in release builds too. It used to be wrapped in
/// `kDebugMode`, which meant a release APK could swallow an error in complete
/// silence - and a device with no log line then looked like a device where
/// nothing had failed. A diagnostic you cannot read on the build that has the
/// problem is not a diagnostic.
void logError(String scope, Object error, [StackTrace? stack]) {
  debugPrint('[Saaty][$scope] $error');
  if (stack != null && kDebugMode) {
    debugPrintStack(stackTrace: stack, maxFrames: 8);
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
