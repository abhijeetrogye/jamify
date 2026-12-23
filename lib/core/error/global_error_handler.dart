import 'package:flutter/foundation.dart';

import '../logging/app_log.dart';

/// Routes uncaught Flutter and platform errors to the log.
/// Call once, before runApp.
void installGlobalErrorHandlers() {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLog.error(
      'global',
      'Flutter error: ${details.exceptionAsString()}',
      error: details.exception,
      stackTrace: details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.error(
      'global',
      'Uncaught platform error',
      error: error,
      stackTrace: stack,
    );
    return true;
  };
}
