/// Coarse categories used by the UI and, later, the outbox retry policy
/// (logic.md section 5.4).
enum FailureKind {
  /// No connection, timeout, DNS failure. Retry later.
  network,

  /// Backend returned a 5xx or unexpected server error. Retry later.
  server,

  /// Session missing, expired, or rejected. Refresh or sign in again.
  auth,

  /// Caller is not allowed to do this (RLS, membership). Do not retry.
  permission,

  /// Requested row or function does not exist. Do not retry.
  notFound,

  /// App is not configured (missing build-time values). Fix the build.
  config,

  /// Anything else.
  unknown,
}

/// An error that is safe to show to the user and to classify.
class AppFailure implements Exception {
  const AppFailure(this.kind, this.message, {this.cause});

  final FailureKind kind;

  /// Short, user-safe description. Never includes keys or SQL.
  final String message;

  /// Original error, kept for logs only.
  final Object? cause;

  bool get isRetryable =>
      kind == FailureKind.network || kind == FailureKind.server;

  @override
  String toString() => 'AppFailure(${kind.name}): $message';
}
