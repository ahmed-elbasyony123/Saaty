import 'package:flutter/foundation.dart';

/// Writes a short error line to the console so failures stay visible.
void logError(String scope, Object error, [StackTrace? stack]) {
  debugPrint('[Saaty][$scope] $error');
  if (stack != null) {
    debugPrint(stack.toString());
  }
}
