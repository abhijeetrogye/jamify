import 'dart:developer' as developer;

/// Minimal tagged logger. Writes to the debugger console and DevTools.
/// Replace the sink with a crash reporter in Phase 8 (architecture.md section 13).
abstract final class AppLog {
  static void info(String tag, String message) =>
      _write(tag, 'INFO', message, null, null);

  static void warn(String tag, String message, {Object? error}) =>
      _write(tag, 'WARN', message, error, null);

  static void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) => _write(tag, 'ERROR', message, error, stackTrace);

  static void _write(
    String tag,
    String level,
    String message,
    Object? error,
    StackTrace? stackTrace,
  ) {
    developer.log(
      message,
      name: 'jamify.$tag',
      level: switch (level) {
        'ERROR' => 1000,
        'WARN' => 900,
        _ => 800,
      },
      error: error,
      stackTrace: stackTrace,
    );
  }
}
